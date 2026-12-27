import SwiftUI

/// Recherche dans la bibliothèque : tous les mots tapés, dans n'importe quel ordre, sans tenir compte
/// des accents, des majuscules ni de la forme de l'apostrophe (« beyonce halo » trouve « Halo – Beyoncé »).
struct Find {
    let words: [String]

    init(_ query: String) {
        words = Find.plain(query).split(whereSeparator: { $0.isWhitespace }).map(String.init)
    }

    var isEmpty: Bool { words.isEmpty }

    static func plain(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .replacingOccurrences(of: "’", with: "'")
    }

    func hits(_ fields: String?...) -> Bool {
        guard !words.isEmpty else { return true }
        let text = Find.plain(fields.compactMap { $0 }.joined(separator: " "))
        return words.allSatisfy { text.contains($0) }
    }
}

extension View {
    /// Champ de recherche toujours visible en haut. Placé par iOS, il finissait en bas de l'écran,
    /// caché derrière la barre d'onglets et le mini-lecteur de l'application.
    func topSearch(_ text: Binding<String>, _ prompt: String) -> some View {
        searchable(text: text, placement: .navigationBarDrawer(displayMode: .always), prompt: prompt)
            .autocorrectionDisabled()
    }
}
