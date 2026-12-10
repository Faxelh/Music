import Foundation

/// « Suite automatique » : quand la file est finie, Music continue tout seul avec
/// des titres proches de celui qui vient de jouer (tempo, énergie, artiste, genre).
enum AutoQueue {
    private static let key = "autoQueue"

    static var enabled: Bool {
        get { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    /// Choisit le morceau qui va le mieux après `song`, sans reprendre ceux déjà joués dans la file.
    static func next(after song: Song?, avoiding played: [Song]) -> Song? {
        let library = LibraryStore.shared
        let analysis = AudioAnalysis.shared
        let excluded = Set(played.suffix(40).map { $0.id })
        let pool = library.songs.filter { !excluded.contains($0.id) }
        guard !pool.isEmpty else { return nil }

        let now = Date().timeIntervalSince1970
        let reference = song.flatMap { analysis.measured(for: $0) }
        var scored: [(song: Song, score: Double)] = []
        for candidate in pool {
            var score = Double.random(in: 0...0.12)   // un peu de hasard, pour ne pas toujours avoir la même suite
            if let reference = reference, let traits = analysis.measured(for: candidate) {
                let bpmGap = reference.bpm > 0 && traits.bpm > 0 ? abs(reference.bpm - traits.bpm) : 40
                score += 0.45 * max(0, 1 - bpmGap / 40)
                score += 0.25 * max(0, 1 - abs(reference.energy - traits.energy) / 0.5)
                score += 0.15 * max(0, 1 - abs(reference.brightness - traits.brightness) / 0.5)
            }
            if let song = song {
                if candidate.displayArtist == song.displayArtist { score += 0.3 }
                if let a = candidate.genre, let b = song.genre, !a.isEmpty, a.caseInsensitiveCompare(b) == .orderedSame {
                    score += 0.2
                }
                if candidate.album != nil, candidate.album == song.album { score += 0.1 }
            }
            if library.favorites.contains(candidate.id) { score += 0.2 }
            // Déjà écouté il y a peu : on le laisse de côté un moment.
            if let last = library.lastPlayed[candidate.id] {
                let days = (now - last) / 86_400
                score -= max(0, 0.5 - days * 0.1)
            }
            scored.append((candidate, score))
        }
        scored.sort { $0.score > $1.score }
        return scored.prefix(8).randomElement()?.song
    }
}
