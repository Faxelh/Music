import ActivityKit
import Combine
import Foundation

/// Panneau Music sur l'écran verrouillé (Activité en direct, iOS 17+) : titre, Favori,
/// Aléatoire, Répéter, précédent, lecture, suivant. Mis à jour quand la lecture change.
@MainActor
final class MusicLiveActivity {
    static let shared = MusicLiveActivity()
    private var bag = Set<AnyCancellable>()
    private var started = false
    /// Dernier état réellement envoyé au panneau (et non simplement préparé).
    private var sentState: Data?
    /// Dernier état à afficher et tâche unique qui l'envoie : les mises à jour partent une par une,
    /// dans l'ordre, et seul le plus récent état compte (plus de panneau en retard sur la lecture).
    private var pending: Any?
    private var worker: Task<Void, Never>?

    static var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "liveActivity") as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: "liveActivity")
            Task { @MainActor in MusicLiveActivity.shared.refresh() }
        }
    }

    /// Appelé au lancement de l'app.
    func start() {
        guard !started else { return }
        started = true
        MusicActivityBridge.handle = { action in
            Task { @MainActor in MusicLiveActivity.perform(action) }
        }
        let engine = AudioEngine.shared
        let library = LibraryStore.shared
        // Lecture/pause : envoi immédiat, sans attente, puis une confirmation une seconde
        // plus tard (iOS peut retarder une mise à jour, le panneau resterait sur le mauvais bouton).
        engine.$isPlaying
            .removeDuplicates()
            // @Published prévient AVANT que la valeur change : sans ce saut d'un tour de boucle,
            // on lisait l'ancien état et le panneau affichait l'inverse de la réalité.
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                AudioEngine.shared.updateRemoteState()
                self?.refresh(force: true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { [weak self] in
                    self?.refresh(force: true)
                }
            }
            .store(in: &bag)
        Publishers.CombineLatest4(engine.$index, engine.$isPlaying, engine.$shuffle, engine.$repeatMode)
            .map { _ in () }
            .merge(with: library.$favorites.map { _ in () }, engine.$queue.map { _ in () })
            .debounce(for: .milliseconds(120), scheduler: RunLoop.main)
            .sink { [weak self] in
                AudioEngine.shared.updateRemoteState()
                self?.refresh()
            }
            .store(in: &bag)
    }

    /// Les boutons du panneau.
    static func perform(_ action: String) {
        let engine = AudioEngine.shared
        switch action {
        case "favorite":
            if let song = engine.current { LibraryStore.shared.toggleFavorite(song) }
        case "shuffle":
            engine.toggleShuffle()
        case "repeat":
            engine.cycleRepeat()
        case "previous":
            engine.previous()
        case "next":
            engine.next()
        case "toggle":
            engine.toggle()
        default:
            break
        }
    }

    func refresh(force: Bool = false) {
        guard #available(iOS 17.0, *) else { return }
        update(force: force)
    }

    /// Envoie l'état le plus récent ; si un envoi est en cours, il sera suivi de celui-ci.
    @available(iOS 17.0, *)
    private func push(_ state: MusicActivityAttributes.ContentState) {
        pending = state
        guard worker == nil else { return }
        worker = Task { @MainActor [weak self] in
            guard let self = self else { return }
            while let next = self.pending as? MusicActivityAttributes.ContentState {
                self.pending = nil
                let content = ActivityContent(state: next, staleDate: nil)
                for activity in Activity<MusicActivityAttributes>.activities where activity.activityState == .active {
                    await activity.update(content)
                }
                // L'état est noté comme envoyé seulement une fois qu'il est vraiment parti.
                self.sentState = try? JSONEncoder().encode(next)
            }
            self.worker = nil
            // Un nouvel état est arrivé pendant le dernier envoi : on repart aussitôt,
            // sinon le panneau resterait sur « lecture » alors que la musique est en pause.
            if let late = self.pending as? MusicActivityAttributes.ContentState {
                self.push(late)
            }
        }
    }

    @available(iOS 17.0, *)
    private func update(force: Bool = false) {
        let engine = AudioEngine.shared
        let activities = Activity<MusicActivityAttributes>.activities
        guard MusicLiveActivity.enabled, let song = engine.current else {
            sentState = nil
            pending = nil
            for activity in activities {
                Task { await activity.end(nil, dismissalPolicy: .immediate) }
            }
            return
        }
        let state = MusicActivityAttributes.ContentState(
            title: song.title,
            artist: song.displayArtist,
            playing: engine.isPlaying,
            favorite: LibraryStore.shared.isFavorite(song),
            shuffle: engine.shuffle,
            repeatMode: engine.repeatMode.rawValue
        )
        let encoded = try? JSONEncoder().encode(state)
        let content = ActivityContent(state: state, staleDate: nil)
        if activities.contains(where: { $0.activityState == .active }) {
            // Même état que celui déjà affiché et rien en attente : inutile de renvoyer.
            if !force, encoded == sentState, pending == nil { return }
            push(state)
        } else if engine.isPlaying, ActivityAuthorizationInfo().areActivitiesEnabled {
            // iOS n'autorise la création que lorsque l'app est à l'écran : sinon, au prochain retour.
            do {
                _ = try Activity.request(attributes: MusicActivityAttributes(), content: content, pushType: nil)
                sentState = encoded
            } catch {
                AudioLog.add("Panneau de l'écran verrouillé impossible : \(error.localizedDescription)")
            }
        }
    }
}
