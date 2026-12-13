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

    /// Plage de la taille du texte : au-delà, les écrans se déforment (boutons, onglets).
    static let scaleRange: ClosedRange<Double> = 0.85...1.25

    /// Taille et police lues une seule fois puis gardées en mémoire : chaque texte de l'app les
    /// demande, et relire les réglages des milliers de fois par affichage ralentissait tout.
    private static var cachedScale: CGFloat?
    private static var cachedFont: AppFont?
    private static let watcher: NSObjectProtocol = NotificationCenter.default.addObserver(
        forName: UserDefaults.didChangeNotification, object: nil, queue: nil
    ) { _ in
        let scale = readScale()
        let font = readFont()
        // Mis à jour tout de suite (avant que l'écran se redessine) quand on est sur le fil principal.
        if Thread.isMainThread {
            cachedScale = scale
            cachedFont = font
        } else {
            DispatchQueue.main.async {
                cachedScale = scale
                cachedFont = font
            }
        }
    }

    private static func readScale() -> CGFloat {
        let value = UserDefaults.standard.object(forKey: "fontScale") as? Double ?? 1
        return CGFloat(min(max(value, scaleRange.lowerBound), scaleRange.upperBound))
    }

    private static func readFont() -> AppFont {
        AppFont(rawValue: UserDefaults.standard.string(forKey: "appFont") ?? "") ?? .standard
    }

    /// Taille du texte choisie dans les Réglages (1 = taille normale).
    static var scale: CGFloat {
        _ = watcher
        if let cachedScale { return cachedScale }
        let value = readScale()
        cachedScale = value
        return value
    }

    static var current: AppFont {
        _ = watcher
        if let cachedFont { return cachedFont }
        let value = readFont()
        cachedFont = value
        return value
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
    /// Police choisie, mais à taille fixe : pour la barre d'onglets et les petits boutons,
    /// qui doivent garder leur place quelle que soit la taille du texte.
    static func uiFixed(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        let choice = AppFont.current
        if let family = choice.family { return .custom(family, fixedSize: size).weight(weight) }
        return .system(size: size, weight: weight, design: choice.design)
    }

    static func ui(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        let choice = AppFont.current
        let scaled = size * AppFont.scale
        if design == .default, let family = choice.family {
            return .custom(family, size: scaled).weight(weight)
        }
        let finalDesign = design == .default ? choice.design : design
        return .system(size: scaled, weight: weight, design: finalDesign)
    }

    /// Police de l'app pour un style de texte (titre, légende…), qui suit aussi la taille du texte d'iOS.
    static func ui(_ style: Font.TextStyle) -> Font {
        let choice = AppFont.current
        let scale = AppFont.scale
        let weight: Font.Weight = style == .headline ? .semibold : .regular
        guard let family = choice.family else {
            // Taille normale : on garde le style d'iOS, qui suit aussi la taille du texte du système.
            if abs(scale - 1) < 0.01 { return .system(style, design: choice.design) }
            return .system(size: AppFont.baseSize(style) * scale, weight: weight, design: choice.design)
        }
        return Font.custom(family, size: AppFont.baseSize(style) * scale, relativeTo: style).weight(weight)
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
              let title = UIFont(name: family, size: 17 * scale),
              let large = UIFont(name: family, size: 34 * scale) else {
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
    @AppStorage("fontScale") private var fontScale = 1.0

    func body(content: Content) -> some View {
        AppFont.applyToNavigationBars()
        // Reconstruit l'écran quand la police change : toutes les tailles relisent le choix.
        return content
            .font(.ui(.body))
            .id("\(appFont)-\(fontScale)")
    }
}

extension View {
    /// Applique la police choisie dans les Réglages à tout l'écran.
    func appFont() -> some View { modifier(AppFontModifier()) }
}

/// Curseur « Taille du texte » des Réglages. La valeur n'est appliquée qu'au lâcher du doigt,
/// car changer la taille reconstruit tout l'écran.
struct FontScaleSlider: View {
    @AppStorage("fontScale") private var fontScale = 1.0
    @State private var draft: Double?

    var body: some View {
        let value = draft ?? fontScale
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                SettingsLabel(title: L("Taille du texte"), icon: "textformat.size", color: .pink)
                Spacer()
                Text("\(Int((value * 100).rounded())) %")
                    .foregroundColor(.secondary)
                    .monospacedDigit()
            }
            Slider(value: Binding(get: { draft ?? fontScale }, set: { draft = $0 }),
                   in: AppFont.scaleRange, step: 0.05) { editing in
                if !editing, let draft {
                    fontScale = draft
                    self.draft = nil
                }
            }
            Text(L("Aperçu du texte"))
                .font(.system(size: CGFloat(17 * value)))
                .foregroundColor(.secondary)
            if abs(fontScale - 1) > 0.01 {
                Button(L("Rétablir la taille par défaut")) { fontScale = 1 }
                    .font(.ui(.footnote))
            }
        }
    }
}
