import Foundation
import Speech

/// Met en face les paroles écrites et ce que l'iPhone entend dans le morceau,
/// pour donner son minutage à chaque ligne (karaoké).
enum LyricsSync {
    /// Réduit un mot à l'essentiel : minuscules, sans accents ni ponctuation.
    static func simplify(_ word: String) -> String {
        let folded = word.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr"))
        return String(folded.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) })
    }

    /// Associe chaque ligne des paroles à un instant du morceau.
    /// `heard` : les mots reconnus avec leur seconde. Renvoie nil si trop peu de mots se retrouvent.
    static func align(lines: [LyricLine], heard: [(word: String, time: Double)], duration: Double) -> [LyricLine]? {
        // Mots des paroles, avec le numéro de leur ligne.
        var words: [String] = []
        var owner: [Int] = []
        for (number, line) in lines.enumerated() {
            for piece in line.text.split(separator: " ") {
                let simple = simplify(String(piece))
                if simple.isEmpty { continue }
                words.append(simple)
                owner.append(number)
            }
        }
        let spoken = heard.map { (word: simplify($0.word), time: $0.time) }.filter { !$0.word.isEmpty }
        guard words.count >= 6, spoken.count >= 6 else { return nil }

        // Trop long : on garde ce qui tient, l'alignement reste bon sur le début.
        let a = Array(words.prefix(1500))
        let ownerA = Array(owner.prefix(1500))
        let b = Array(spoken.prefix(2000))

        // Plus longue suite de mots communs, dans l'ordre (les deux textes avancent ensemble).
        let rows = a.count + 1
        let columns = b.count + 1
        var table = [Int32](repeating: 0, count: rows * columns)
        for i in stride(from: a.count - 1, through: 0, by: -1) {
            for j in stride(from: b.count - 1, through: 0, by: -1) {
                let here = i * columns + j
                if a[i] == b[j].word {
                    table[here] = table[here + columns + 1] + 1
                } else {
                    table[here] = max(table[here + columns], table[here + 1])
                }
            }
        }
        var times = [Double?](repeating: nil, count: a.count)
        var matched = 0
        var i = 0
        var j = 0
        while i < a.count && j < b.count {
            if a[i] == b[j].word {
                times[i] = b[j].time
                matched += 1
                i += 1
                j += 1
            } else if table[(i + 1) * columns + j] >= table[i * columns + j + 1] {
                i += 1
            } else {
                j += 1
            }
        }
        // Moins d'un mot sur cinq retrouvé : la reconnaissance n'a pas compris ce morceau.
        guard Double(matched) / Double(a.count) > 0.2 else { return nil }

        // Instant de chaque ligne : le premier mot retrouvé de la ligne.
        var lineTimes = [Double?](repeating: nil, count: lines.count)
        for index in 0..<a.count {
            guard let time = times[index] else { continue }
            let line = ownerA[index]
            if lineTimes[line] == nil { lineTimes[line] = time }
        }
        // Lignes sans aucun mot retrouvé : on les place entre leurs voisines.
        var previousKnown: Int?
        for line in 0..<lines.count {
            guard lineTimes[line] != nil else { continue }
            if let previous = previousKnown, line - previous > 1,
               let before = lineTimes[previous], let after = lineTimes[line], after > before {
                let gap = (after - before) / Double(line - previous)
                for middle in (previous + 1)..<line {
                    lineTimes[middle] = before + gap * Double(middle - previous)
                }
            }
            previousKnown = line
        }
        // Et on garde un ordre croissant, même si la reconnaissance s'est trompée quelque part.
        var last = 0.0
        for line in 0..<lines.count {
            if var time = lineTimes[line] {
                if time < last { time = last + 0.1 }
                if duration > 0 { time = min(time, duration) }
                lineTimes[line] = time
                last = time
            }
        }
        var result: [LyricLine] = []
        for (number, line) in lines.enumerated() {
            var copy = line
            copy.time = lineTimes[number]
            result.append(copy)
        }
        guard result.contains(where: { $0.time != nil }) else { return nil }
        return result
    }

    /// Les mots entendus par la reconnaissance vocale, avec leur seconde.
    static func heard(from segments: [SFTranscriptionSegment]) -> [(word: String, time: Double)] {
        segments.map { (word: $0.substring, time: $0.timestamp) }
    }
}
