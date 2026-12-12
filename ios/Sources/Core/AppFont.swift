import SwiftUI

/// Police de l'app, au choix dans les Réglages. Ce sont les quatre familles d'Apple (aucun
/// fichier de police à télécharger) : elles s'appliquent à tous les textes qui n'imposent pas
/// déjà leur propre famille.
enum AppFont: String, CaseIterable, Identifiable {
    case standard, rounded, serif, mono
    var id: String { rawValue }

    var name: String {
        switch self {
        case .standard: return L("Standard")
        case .rounded: return L("Arrondie")
        case .serif: return L("Élégante (serif)")
        case .mono: return L("Machine à écrire")
        }
    }

    var design: Font.Design {
        switch self {
        case .standard: return .default
        case .rounded: return .rounded
        case .serif: return .serif
        case .mono: return .monospaced
        }
    }
}

private struct AppFontModifier: ViewModifier {
    @AppStorage("appFont") private var appFont = AppFont.standard.rawValue

    func body(content: Content) -> some View {
        let design = (AppFont(rawValue: appFont) ?? .standard).design
        if #available(iOS 16.1, *) {
            content.fontDesign(design)
        } else {
            content
        }
    }
}

extension View {
    /// Applique la police choisie dans les Réglages à tout l'écran.
    func appFont() -> some View { modifier(AppFontModifier()) }
}
