import Foundation

/// Choisit les bonnes paroles en ligne : même titre, même artiste, même durée.
/// Avant, le premier résultat synchronisé était pris même s'il s'agissait d'une autre chanson
/// ou d'une autre version (clip avec intro, version live…), d'où des paroles fausses ou décalées.
enum LyricsMatch {
    /// Écart de durée maximal pour garder la synchronisation : au-delà, les temps seraient décalés.
    static let syncedTolerance: Double = 4

    static func tokens(_ text: String) -> Set<String> {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        let ignored: Set<String> = ["the", "le", "la", "les", "a", "an", "de", "du", "des", "el", "los", "official", "video", "audio", "clip", "lyrics", "paroles", "hd", "4k"]
        return Set(folded.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty && !ignored.contains($0) })
    }

    /// Part des mots en commun (0…1).
    static func similarity(_ a: String, _ b: String) -> Double {
        let x = tokens(a)
        let y = tokens(b)
        guard !x.isEmpty, !y.isEmpty else { return 0 }
        return Double(x.intersection(y).count) / Double(max(x.count, y.count))
    }

    /// Note d'un résultat ; nil si ce n'est manifestement pas la même chanson.
    static func score(track: String, artist: String, duration: Double, synced: Bool,
                      title: String, wantedArtist: String?, wantedDuration: Double) -> Double? {
        let titleScore = similarity(track, title)
        guard titleScore >= 0.5 else { return nil }
        var artistScore = 0.0
        if let wanted = wantedArtist, !tokens(wanted).isEmpty {
            artistScore = similarity(artist, wanted) > 0 || !tokens(artist).intersection(tokens(wanted)).isEmpty ? 1 : 0
            // Artiste différent : seulement si le titre est identique (reprise, artiste mal renseigné).
            if artistScore == 0 && titleScore < 0.9 { return nil }
        }
        var durationScore = 0.5
        if wantedDuration > 0, duration > 0 {
            let gap = abs(duration - wantedDuration)
            if gap > 15 { return nil }
            durationScore = max(0, 1 - gap / 8)
        }
        return titleScore * 3 + artistScore * 2 + durationScore * 2 + (synced ? 1 : 0)
    }

    /// Les paroles synchronisées ne sont gardées que si la durée correspond (sinon : texte simple).
    static func keepsSync(duration: Double, wantedDuration: Double) -> Bool {
        wantedDuration <= 0 || duration <= 0 || abs(duration - wantedDuration) <= syncedTolerance
    }

    /// « Artiste - Titre (Clip officiel) » sans artiste connu → (titre, artiste).
    static func guess(title raw: String, artist known: String?, clean: (String) -> String) -> (title: String, artist: String?) {
        var title = clean(raw)
        var artist = known?.trimmingCharacters(in: .whitespaces)
        if artist?.isEmpty == true { artist = nil }
        for separator in [" - ", " – ", " — "] {
            if let range = title.range(of: separator) {
                let left = title[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
                let right = title[range.upperBound...].trimmingCharacters(in: .whitespaces)
                if !left.isEmpty, !right.isEmpty {
                    if artist == nil || similarity(left, artist ?? "") > 0 {
                        artist = artist ?? left
                        title = right
                    }
                }
                break
            }
        }
        return (title, artist)
    }
}
