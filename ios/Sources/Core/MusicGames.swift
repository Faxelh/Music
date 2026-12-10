import AVFoundation
import Foundation

/// Morceaux utilisables dans les jeux : le fichier doit exister (la musique de l'iPhone doit avoir été préparée).
enum GameSongs {
    static func playable(_ song: Song) -> Bool {
        (song.duration == 0 || song.duration > 15) && FileManager.default.fileExists(atPath: song.url.path)
    }
}

/// Classement « Duel » : chaque choix entre deux titres met à jour une note (système Elo, départ à 1500).
final class DuelStore: ObservableObject {
    static let shared = DuelStore()

    @Published private(set) var ratings: [String: Double] = [:]
    @Published private(set) var seen: [String: Int] = [:]
    @Published private(set) var total = 0
    private var lastPair: Set<String> = []

    private let key = "duelStore.v1"

    private struct Saved: Codable {
        var ratings: [String: Double]
        var seen: [String: Int]
        var total: Int
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode(Saved.self, from: data) {
            ratings = saved.ratings
            seen = saved.seen
            total = saved.total
        }
    }

    func rating(_ id: String) -> Double { ratings[id] ?? 1500 }

    /// Remet en place le classement d'une sauvegarde.
    func restore(ratings saved: [String: Double], seen savedSeen: [String: Int], total savedTotal: Int, merge: Bool) {
        if merge {
            ratings.merge(saved) { current, _ in current }
            seen.merge(savedSeen) { current, new in max(current, new) }
            total = max(total, savedTotal)
        } else {
            ratings = saved
            seen = savedSeen
            total = savedTotal
        }
        save()
    }

    func record(winner: Song, loser: Song) {
        let a = rating(winner.id)
        let b = rating(loser.id)
        let expected = 1 / (1 + pow(10, (b - a) / 400))
        let k = 32.0
        ratings[winner.id] = a + k * (1 - expected)
        ratings[loser.id] = b - k * (1 - expected)
        seen[winner.id, default: 0] += 1
        seen[loser.id, default: 0] += 1
        total += 1
        save()
    }

    func reset() {
        ratings = [:]
        seen = [:]
        total = 0
        save()
    }

    /// Titres déjà départagés, du mieux noté au moins bien noté.
    func ranking(in songs: [Song]) -> [Song] {
        songs.filter { (seen[$0.id] ?? 0) > 0 }
            .sorted { rating($0.id) > rating($1.id) }
    }

    /// Un nouveau duel : on départage en priorité les titres les moins vus, contre un titre de note proche.
    func nextPair(from songs: [Song]) -> [Song]? {
        guard songs.count >= 2 else { return nil }
        for _ in 0..<6 {
            let fewest = songs.sorted { (seen[$0.id] ?? 0) < (seen[$1.id] ?? 0) }.prefix(12)
            guard let first = fewest.randomElement() else { return nil }
            let others = songs.filter { $0.id != first.id }.shuffled().prefix(10)
            guard let second = others.min(by: { abs(rating($0.id) - rating(first.id)) < abs(rating($1.id) - rating(first.id)) }) else { return nil }
            let ids: Set<String> = [first.id, second.id]
            if ids == lastPair && songs.count > 3 { continue }
            lastPair = ids
            return Bool.random() ? [first, second] : [second, first]
        }
        return Array(songs.shuffled().prefix(2))
    }

    private func save() {
        let saved = Saved(ratings: ratings, seen: seen, total: total)
        if let data = try? JSONEncoder().encode(saved) { UserDefaults.standard.set(data, forKey: key) }
    }
}

/// Joue un court extrait d'un morceau, à part du lecteur principal.
final class SnippetPlayer: ObservableObject {
    @Published private(set) var playingID: String?
    private var player: AVAudioPlayer?
    private var timer: Timer?

    /// `fraction` : endroit du morceau où commence l'extrait (0…1) ; sinon vers le premier tiers.
    func play(_ song: Song, seconds: Double = 8, fraction: Double? = nil) {
        stop()
        guard let item = try? AVAudioPlayer(contentsOf: song.url) else { return }
        let length = item.duration
        let wanted = length * (fraction ?? (length > 40 ? 0.3 : 0))
        item.currentTime = max(0, min(wanted, max(0, length - seconds - 0.5)))
        item.volume = 1
        item.prepareToPlay()
        item.play()
        player = item
        playingID = song.id
        timer = Timer.scheduledTimer(withTimeInterval: max(1, seconds), repeats: false) { [weak self] _ in
            self?.fadeOut()
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        player?.stop()
        player = nil
        playingID = nil
    }

    private func fadeOut() {
        player?.setVolume(0, fadeDuration: 0.4)
        timer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
            self?.stop()
        }
    }
}

/// Une question du blind test : quel est ce titre ?
struct QuizQuestion: Identifiable {
    let id = UUID()
    let song: Song
    let options: [Song]
    let fraction: Double
}

enum BlindTest {
    /// Questions tirées au hasard ; les mauvaises réponses ont un autre titre que la bonne.
    static func questions(from songs: [Song], count: Int) -> [QuizQuestion] {
        guard songs.count >= 4 else { return [] }
        let chosen = Array(songs.shuffled().prefix(count))
        return chosen.map { song in
            let title = song.title.lowercased()
            let wrong = songs.filter { $0.id != song.id && $0.title.lowercased() != title }
                .shuffled()
                .prefix(3)
            let options = (Array(wrong) + [song]).shuffled()
            return QuizQuestion(song: song, options: options, fraction: Double.random(in: 0.15...0.6))
        }
    }
}
