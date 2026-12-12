import SwiftUI
import UIKit

/// Police de l'app, au choix dans les Réglages. Uniquement des polices déjà présentes sur
/// l'iPhone (rien à télécharger). Les quatre premières sont les familles d'Apple, les autres
/// des polices classiques d'iOS.
enum AppFont: String, CaseIterable, Identifiable {
    case standard, rounded, serif, mono
    case avenir, helvetica, futura, gill, optima
    case georgia, palatino, baskerville, didot, hoefler
    case typewriter, chalkboard, marker, noteworthy, copperplate

    var id: String { rawValue }

    static var current: AppFont {
        AppFont(rawValue: UserDefaults.standard.string(forKey: "appFont") ?? "") ?? .standard
    }

    var name: String {
        switch self {
        case .standard: return L("Standard")
        case .rounded: return L("Arrondie")
        case .serif: return L("Élégante (serif)")
        case .mono: return L("Machine à écrire")
        case .avenir: return "Avenir Next"
        case .helvetica: return "Helvetica Neue"
        case .futura: return "Futura"
        case .gill: return "Gill Sans"
        case .optima: return "Optima"
        case .georgia: return "Georgia"
        case .palatino: return "Palatino"
        case .baskerville: return "Baskerville"
        case .didot: return "Didot"
        case .hoefler: return "Hoefler Text"
        case .typewriter: return "American Typewriter"
        case .chalkboard: return "Chalkboard"
        case .marker: return "Marker Felt"
        case .noteworthy: return "Noteworthy"
        case .copperplate: return "Copperplate"
        }
    }

    /// Nom de la famille iOS, ou nil pour les familles système d'Apple.
    var family: String? {
        switch self {
        case .standard, .rounded, .serif, .mono: return nil
        case .chalkboard: return "Chalkboard SE"
        default: return name
        }
    }

    var design: Font.Design {
        switch self {
        case .rounded: return .rounded
        case .serif: return .serif
        case .mono: return .monospaced
        default: return .default
        }
    }

    /// Exemple de police pour la liste des Réglages.
    func sample(size: CGFloat = 17) -> Font {
        if let family { return .custom(family, size: size) }
        return .system(size: size, design: design)
    }
}

extension Font {
    /// Police de l'app pour une taille donnée : suit le choix des Réglages.
    /// Une famille imposée (chiffres arrondis, code…) reste celle d'Apple.
    static func ui(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        let choice = AppFont.current
        if design == .default, let family = choice.family {
            return .custom(family, size: size).weight(weight)
        }
        let finalDesign = design == .default ? choice.design : design
        return .system(size: size, weight: weight, design: finalDesign)
    }

    /// Police de l'app pour un style de texte (titre, légende…), qui suit aussi la taille du texte d'iOS.
    static func ui(_ style: Font.TextStyle) -> Font {
        let choice = AppFont.current
        guard let family = choice.family else {
            return .system(style, design: choice.design)
        }
        let font = Font.custom(family, size: AppFont.baseSize(style), relativeTo: style)
        return style == .headline ? font.weight(.semibold) : font
    }
}

extension AppFont {
    static func baseSize(_ style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: return 34
        case .title: return 28
        case .title2: return 22
        case .title3: return 20
        case .headline, .body: return 17
        case .callout: return 16
        case .subheadline: return 15
        case .footnote: return 13
        case .caption: return 12
        case .caption2: return 11
        @unknown default: return 17
        }
    }

    /// Titres des barres de navigation (UIKit) dans la même police.
    static func applyToNavigationBars() {
        let bar = UINavigationBar.appearance()
        guard let family = current.family,
              let title = UIFont(name: family, size: 17),
              let large = UIFont(name: family, size: 34) else {
            bar.titleTextAttributes = nil
            bar.largeTitleTextAttributes = nil
            return
        }
        let bold = { (font: UIFont) -> UIFont in
            guard let descriptor = font.fontDescriptor.withSymbolicTraits(.traitBold) else { return font }
            return UIFont(descriptor: descriptor, size: font.pointSize)
        }
        bar.titleTextAttributes = [.font: bold(title)]
        bar.largeTitleTextAttributes = [.font: bold(large)]
    }
}

private struct AppFontModifier: ViewModifier {
    @AppStorage("appFont") private var appFont = AppFont.standard.rawValue

    func body(content: Content) -> some View {
        AppFont.applyToNavigationBars()
        // Reconstruit l'écran quand la police change : toutes les tailles relisent le choix.
        return content
            .font(.ui(.body))
            .id(appFont)
    }
}

extension View {
    /// Applique la police choisie dans les Réglages à tout l'écran.
    func appFont() -> some View { modifier(AppFontModifier()) }
}
