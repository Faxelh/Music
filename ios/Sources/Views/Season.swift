import SwiftUI

/// Vœux des fêtes : trouvés avec la date de l'iPhone, sans réseau, et de retour chaque année.
struct Season: Equatable {
    enum Kind: String { case noel, reveillon, nouvelAn }

    let kind: Kind
    let year: Int

    var key: String { kind.rawValue + "-" + String(year) }

    static let switchKey = "seasonWishes"

    /// La fête du jour, s'il y en a une. En russe, Noël est le 7 janvier.
    static func at(_ date: Date, russian: Bool) -> Season? {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return nil }
        if month == 12 && day == 31 { return Season(kind: .reveillon, year: year + 1) }
        if month == 1 && day <= 5 { return Season(kind: .nouvelAn, year: year) }
        if russian { return month == 1 && (6...8).contains(day) ? Season(kind: .noel, year: year) : nil }
        return month == 12 && (24...26).contains(day) ? Season(kind: .noel, year: year) : nil
    }

    static var current: Season? {
        guard UserDefaults.standard.object(forKey: switchKey) as? Bool ?? true else { return nil }
        return at(Date(), russian: Lang.locale.identifier.hasPrefix("ru"))
    }

    /// Remplace « Bonjour » sur l'accueil.
    var hello: String {
        switch kind {
        case .noel: return L("Joyeux Noël")
        case .reveillon: return L("Joyeux réveillon")
        case .nouvelAn: return L("Bonne année")
        }
    }

    var title: String {
        kind == .nouvelAn ? L("Bonne année {year}", ["year": String(year)]) : hello
    }

    var message: String {
        let words = ["app": FaxelApps.me, "year": String(year)]
        switch kind {
        case .noel:
            return L("Que cette fête vous apporte de la joie, de la paix et de beaux moments avec ceux que vous aimez.")
        case .reveillon:
            return L("Merci d'avoir passé cette année avec {app}. Profitez de la soirée, et à tout de suite en {year}.", words)
        case .nouvelAn:
            return L("Santé, joie et réussite, pour vous et pour vos proches. Merci de faire partie de l'aventure {app}.", words)
        }
    }

    var signature: String { L("{app} vous souhaite le meilleur", ["app": FaxelApps.me]) }

    var icon: String {
        switch kind {
        case .noel: return "gift.fill"
        case .reveillon: return "moon.stars.fill"
        case .nouvelAn: return "sparkles"
        }
    }

    var colors: [Color] {
        kind == .noel
            ? [Color(red: 0.05, green: 0.36, blue: 0.24), Color(red: 0.72, green: 0.13, blue: 0.18)]
            : [Color(red: 0.16, green: 0.13, blue: 0.42), Color(red: 0.55, green: 0.20, blue: 0.78)]
    }
}

final class SeasonCenter: ObservableObject {
    static let shared = SeasonCenter()

    @Published private(set) var shown: Season?
    @Published private(set) var hidden = UserDefaults.standard.string(forKey: "seasonHidden") ?? ""

    /// Au premier passage pendant la fête : les vœux s'affichent, une seule fois.
    func offer() {
        guard let season = Season.current, UserDefaults.standard.string(forKey: "seasonSeen") != season.key else { return }
        UserDefaults.standard.set(season.key, forKey: "seasonSeen")
        show(season)
    }

    func show(_ season: Season) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) { shown = season }
    }

    func close() {
        withAnimation(.easeOut(duration: 0.25)) { shown = nil }
    }

    /// La carte de l'accueil est rangée jusqu'à la prochaine fête.
    func hide(_ season: Season) {
        UserDefaults.standard.set(season.key, forKey: "seasonHidden")
        withAnimation(.easeOut(duration: 0.25)) { hidden = season.key }
    }
}

/// Neige à Noël, confettis au Nouvel An. S'arrête au bout de quelques secondes : l'iPhone ne chauffe pas.
private struct SeasonParticles: View {
    let snow: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()
    @State private var still = false

    private struct Flake {
        let x, y, size, speed, phase, hue: Double
    }

    private static let flakes: [Flake] = (0..<48).map { index in
        func part(_ step: Double) -> Double { (Double(index + 1) * step).truncatingRemainder(dividingBy: 1) }
        return Flake(x: part(0.618034), y: part(0.414214), size: 4 + part(0.732051) * 6,
                     speed: 0.05 + part(0.236068) * 0.09, phase: part(0.302776) * 6.28, hue: part(0.541381))
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: still || reduceMotion)) { moment in
            let time = reduceMotion ? 0 : moment.date.timeIntervalSince(start)
            Canvas { context, size in
                for flake in Self.flakes {
                    let fall = (flake.y + time * flake.speed).truncatingRemainder(dividingBy: 1.1) - 0.05
                    let x = (flake.x + sin(time * 0.9 + flake.phase) * 0.025) * size.width
                    let y = fall * size.height
                    if snow {
                        let dot = CGRect(x: x, y: y, width: flake.size, height: flake.size)
                        context.fill(Path(ellipseIn: dot), with: .color(.white.opacity(0.45 + flake.hue * 0.45)))
                    } else {
                        var piece = context
                        piece.translateBy(x: x, y: y)
                        piece.rotate(by: .radians(time * 2 + flake.phase))
                        let paper = CGRect(x: -flake.size / 2, y: -flake.size / 4, width: flake.size * 1.3, height: flake.size * 0.6)
                        piece.fill(Path(paper), with: .color(Color(hue: flake.hue, saturation: 0.8, brightness: 1)))
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            try? await Task.sleep(nanoseconds: 14_000_000_000)
            still = true
        }
    }
}

/// Les vœux en plein écran, au premier passage ou en touchant la carte de l'accueil.
private struct SeasonCard: View {
    let season: Season

    var body: some View {
        ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture { SeasonCenter.shared.close() }
            SeasonParticles(snow: season.kind == .noel)
                .ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: season.icon)
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 84, height: 84)
                    .background(Circle().fill(Color.white.opacity(0.16)))
                Text(season.title)
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6)
                Text(season.message)
                    .font(.ui(size: 16))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(season.signature)
                    .font(.ui(size: 13, weight: .semibold))
                    .opacity(0.8)
                Button { SeasonCenter.shared.close() } label: {
                    Text(L("Merci !"))
                        .font(.ui(size: 17, weight: .bold))
                        .foregroundColor(season.colors[0])
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(Capsule().fill(Color.white))
                }
                .padding(.top, 6)
                ShareLink(item: season.title + " !\n" + season.message) {
                    Label(L("Partager mes vœux"), systemImage: "square.and.arrow.up")
                        .font(.ui(size: 15, weight: .semibold))
                        .frame(height: 36)
                }
            }
            .foregroundColor(.white)
            .padding(24)
            .frame(maxWidth: 340)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(LinearGradient(colors: season.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .shadow(color: .black.opacity(0.4), radius: 24, y: 10)
            .padding(24)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isModal)
    }
}

/// Carte discrète de l'accueil pendant les fêtes : la toucher rouvre les vœux, la croix la range.
struct SeasonBanner: View {
    @ObservedObject private var center = SeasonCenter.shared
    @AppStorage(Season.switchKey) private var enabled = true

    var body: some View {
        if enabled, let season = Season.current, center.hidden != season.key {
            HStack(spacing: 12) {
                Button { center.show(season) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: season.icon)
                            .font(.system(size: 22, weight: .semibold))
                            .frame(width: 46, height: 46)
                            .background(Circle().fill(Color.white.opacity(0.18)))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(season.title).font(.ui(size: 17, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
                            Text(season.message).font(.ui(size: 13)).opacity(0.9).lineLimit(2).multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                Button { center.hide(season) } label: {
                    Image(systemName: "xmark").font(.system(size: 12, weight: .heavy)).frame(width: 32, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(L("Fermer"))
            }
            .buttonStyle(.plain)
            .foregroundColor(.white)
            .padding(.leading, 14)
            .padding(.trailing, 8)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(LinearGradient(colors: season.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .padding(.horizontal, 16)
        }
    }
}

private struct SeasonWishes: ViewModifier {
    /// Vidéo en lecture, app verrouillée : les vœux attendent.
    let busy: Bool
    @ObservedObject private var center = SeasonCenter.shared
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .overlay {
                if let season = center.shown {
                    SeasonCard(season: season).transition(.opacity)
                }
            }
            .task(id: scenePhase == .active && !busy) {
                guard scenePhase == .active && !busy else { return }
                try? await Task.sleep(nanoseconds: 1_600_000_000)
                if !Task.isCancelled { center.offer() }
            }
    }
}

extension View {
    func seasonWishes(busy: Bool = false) -> some View { modifier(SeasonWishes(busy: busy)) }
}
