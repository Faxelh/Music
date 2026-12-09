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
    private var lastState: Data?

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
        Publishers.CombineLatest4(engine.$index, engine.$isPlaying, engine.$shuffle, engine.$repeatMode)
            .map { _ in () }
            .merge(with: library.$favorites.map { _ in () }, engine.$queue.map { _ in () })
            .debounce(for: .milliseconds(250), scheduler: RunLoop.main)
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

    func refresh() {
        guard #available(iOS 17.0, *) else { return }
        update()
    }

    @available(iOS 17.0, *)
    private func update() {
        let engine = AudioEngine.shared
        let activities = Activity<MusicActivityAttributes>.activities
        guard MusicLiveActivity.enabled, let song = engine.current else {
            lastState = nil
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
        if let activity = activities.first(where: { $0.activityState == .active }) {
            guard encoded != lastState else { return }
            lastState = encoded
            Task { await activity.update(content) }
        } else if engine.isPlaying, ActivityAuthorizationInfo().areActivitiesEnabled {
            // iOS n'autorise la création que lorsque l'app est à l'écran : sinon, au prochain retour.
            do {
                _ = try Activity.request(attributes: MusicActivityAttributes(), content: content, pushType: nil)
                lastState = encoded
            } catch {
                AudioLog.add("Panneau de l'écran verrouillé impossible : \(error.localizedDescription)")
            }
        }
    }
}
