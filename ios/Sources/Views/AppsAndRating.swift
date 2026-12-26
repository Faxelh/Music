import SwiftUI
import UIKit

/// Les applications de Faxel, à installer depuis SideStore ou GitHub.
enum FaxelApps {
    static let me = "Music"
    static let meRepo = "Faxelh/Music"

    /// Toutes les applications de Faxel, par ordre alphabétique.
    static let catalog: [CatalogApp] = [
        CatalogApp(name: "Cinevo", repo: "Faxelh/Cinevo", image: "AppCinevo",
                   pitch: "Vos vidéos et séries hors ligne : téléchargement, sous-titres IA, doublage et plus.",
                   platforms: [.iphone, .android, .windows], scheme: "faxel"),
        CatalogApp(name: "Fremote", repo: "Faxelh/fremote", image: "AppFremote",
                   pitch: "Télécommande Google TV et Android TV : croix, clavier, pavé tactile, lanceur d'apps. Rien à installer sur la télé.",
                   platforms: [.iphone, .android, .windows]),
        CatalogApp(name: "Music", repo: "Faxelh/Music", image: "AppMusic",
                   pitch: "Votre musique hors ligne : paroles synchronisées, égaliseur, karaoké, sonneries et plus.",
                   platforms: [.iphone, .android], scheme: "faxelmusic"),
        CatalogApp(name: "Nyx Downloader", repo: "Faxelh/Nyx-Downloader-3.0.0", image: nil,
                   pitch: "Téléchargeur de vidéos et de sons pour PC, avec convertisseur MP3 et MP4.",
                   platforms: [.windows]),
    ]
    /// Adresse des avis par e-mail.
    static let feedbackMail = "kwadioh@gmail.com"

    static func source(_ repo: String) -> String { "https://github.com/\(repo)/releases/download/ios-source/source.json" }
    static func releases(_ repo: String) -> URL { URL(string: "https://github.com/\(repo)/releases")! }

    static var shortVersion: String? { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String }

    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }

    static var device: String { "\(UIDevice.current.model), iOS \(UIDevice.current.systemVersion)" }
}

/// Trouve le dernier fichier publié (.ipa, .apk) dans les « Releases » GitHub d'un dépôt.
/// Les builds publient des versions « ios-N » et « android-N » séparées, plus « ios-source » :
/// l'adresse « releases/latest/download/… » tombe alors souvent sur une version sans ce fichier (erreur 404).
enum ReleaseFinder {
    static func latestAsset(repo: String, suffix: String) async -> URL? {
        guard let api = URL(string: "https://api.github.com/repos/\(repo)/releases?per_page=40") else { return nil }
        var request = URLRequest(url: api, timeoutInterval: 12)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        guard let reply = try? await URLSession.shared.data(for: request),
              (reply.1 as? HTTPURLResponse)?.statusCode == 200,
              let releases = try? JSONSerialization.jsonObject(with: reply.0) as? [[String: Any]] else { return nil }
        for release in releases where (release["draft"] as? Bool) != true {
            for asset in release["assets"] as? [[String: Any]] ?? [] {
                if let name = asset["name"] as? String, name.lowercased().hasSuffix(suffix),
                   let link = asset["browser_download_url"] as? String, let url = URL(string: link) { return url }
            }
        }
        return nil
    }
}

/// Une application de Faxel, telle qu'elle est présentée dans « Nos applications ».
struct CatalogApp: Identifiable {
    enum Platform: String {
        case iphone = "iPhone", android = "Android", windows = "Windows"

        var symbol: String {
            switch self {
            case .iphone: return "iphone"
            case .android: return "candybarphone"
            case .windows: return "desktopcomputer"
            }
        }
    }

    let name: String
    let repo: String
    /// Vraie icône de l'app (dans les ressources), sinon un pictogramme.
    let image: String?
    let pitch: String
    let platforms: [Platform]
    /// Adresse qui ouvre l'app si elle est installée.
    var scheme: String?

    var id: String { repo }
    var isMe: Bool { repo == FaxelApps.meRepo }
    var page: URL { URL(string: "https://github.com/\(repo)")! }
    var installed: Bool {
        guard let scheme, let url = URL(string: scheme + "://") else { return false }
        return UIApplication.shared.canOpenURL(url)
    }
}

/// Versions publiées, demandées à GitHub une fois par heure au plus.
final class CatalogStore: ObservableObject {
    static let shared = CatalogStore()

    @Published private(set) var versions: [String: String] = [:]
    @Published private(set) var setups: [String: URL] = [:]
    private var asked = Date.distantPast

    func refresh() async {
        guard Date().timeIntervalSince(asked) > 3600 else { return }
        asked = Date()
        for app in FaxelApps.catalog {
            if app.platforms.contains(.iphone) {
                if let version = await Self.iphoneVersion(app.repo) { await MainActor.run { versions[app.repo] = version } }
            } else if let setup = await ReleaseFinder.latestAsset(repo: app.repo, suffix: ".exe") {
                await MainActor.run { setups[app.repo] = setup }
            }
        }
    }

    private static func iphoneVersion(_ repo: String) async -> String? {
        guard let url = URL(string: FaxelApps.source(repo)),
              let reply = try? await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 12)),
              let source = try? JSONSerialization.jsonObject(with: reply.0) as? [String: Any],
              let app = (source["apps"] as? [[String: Any]])?.first,
              let newest = (app["versions"] as? [[String: Any]])?.first else { return nil }
        return newest["version"] as? String
    }
}

/// « Nos applications » : toutes les apps de Faxel, avec de quoi les ouvrir ou les installer.
struct OtherAppView: View {
    @Environment(\.openURL) private var openURL
    @ObservedObject private var store = CatalogStore.shared
    @State private var copied: String?
    @State private var searching: String?
    @State private var notFound: CatalogApp?

    /// Ajoute une source à SideStore (ou AltStore si SideStore n'est pas installé).
    private func addSource(_ link: String) {
        let encoded = link.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? link
        if let url = URL(string: "sidestore://source?url=" + encoded) {
            openURL(url) { accepted in
                if !accepted, let alt = URL(string: "altstore://source?url=" + encoded) { openURL(alt) }
            }
        }
    }

    /// Ouvre le dernier .ipa publié ; s'il n'y en a pas, la page des versions avec une explication.
    private func downloadLatest(_ app: CatalogApp) {
        guard searching == nil else { return }
        searching = app.repo
        Task {
            let url = await ReleaseFinder.latestAsset(repo: app.repo, suffix: ".ipa")
            await MainActor.run {
                searching = nil
                if let url { openURL(url) } else { notFound = app }
            }
        }
    }

    private func icon(_ app: CatalogApp) -> some View {
        Group {
            if let image = app.image {
                Image(image).resizable().scaledToFit()
            } else {
                Image(systemName: "arrow.down.to.line")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(LinearGradient(colors: [Color.indigo, Color.black], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
        }
        .frame(width: 64, height: 64)
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
    }

    private func header(_ app: CatalogApp) -> some View {
        HStack(alignment: .top, spacing: 14) {
            icon(app)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(app.name).font(.ui(size: 20, weight: .bold))
                    if app.isMe {
                        Text(L("Cette application"))
                            .font(.ui(size: 11, weight: .bold))
                            .foregroundColor(.accentColor)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.accentColor.opacity(0.15)))
                    }
                }
                Text(L(app.pitch)).font(.ui(size: 14)).foregroundColor(.secondary)
                HStack(spacing: 10) {
                    ForEach(app.platforms, id: \.rawValue) { platform in
                        Label(platform.rawValue, systemImage: platform.symbol)
                            .labelStyle(PlatformLabel())
                    }
                }
                .font(.ui(size: 12, weight: .semibold))
                .foregroundColor(.secondary)
                if let version = app.isMe ? FaxelApps.shortVersion : store.versions[app.repo] {
                    Text(L("Version {version}", ["version": version])).font(.ui(size: 12)).foregroundColor(.secondary)
                }
            }
        }
        .padding(.vertical, 6)
    }

    private struct PlatformLabel: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 4) {
                configuration.icon
                configuration.title
            }
        }
    }

    @ViewBuilder
    private func actions(_ app: CatalogApp) -> some View {
        if app.isMe {
            ShareLink(item: app.page) {
                Label(L("Partager le lien"), systemImage: "square.and.arrow.up")
            }
        } else if app.platforms.contains(.iphone) {
            if app.installed, let scheme = app.scheme, let url = URL(string: scheme + "://") {
                Button { openURL(url) } label: {
                    Label(L("Ouvrir {app}", ["app": app.name]), systemImage: "arrow.up.forward.app.fill")
                }
            }
            Button { addSource(FaxelApps.source(app.repo)) } label: {
                Label(L("Ajouter à SideStore"), systemImage: "plus.app.fill")
            }
            Menu {
                Button {
                    UIPasteboard.general.string = FaxelApps.source(app.repo)
                    copied = app.repo
                } label: {
                    Label(L("Copier l'adresse de la source"), systemImage: "doc.on.doc")
                }
                Button { downloadLatest(app) } label: {
                    Label(L("Télécharger le dernier IPA"), systemImage: "arrow.down.circle")
                }
                Button { openURL(FaxelApps.releases(app.repo)) } label: {
                    Label(L("Page GitHub (IPA et Android)"), systemImage: "safari")
                }
                ShareLink(item: app.page) {
                    Label(L("Partager le lien"), systemImage: "square.and.arrow.up")
                }
            } label: {
                if searching == app.repo {
                    Label(L("Recherche de la dernière version…"), systemImage: "hourglass")
                } else if copied == app.repo {
                    Label(L("Adresse copiée"), systemImage: "checkmark.circle.fill")
                } else {
                    Label(L("Autres options"), systemImage: "ellipsis.circle")
                }
            }
        } else {
            // Application pour PC : l'iPhone peut seulement en envoyer le lien.
            if let setup = store.setups[app.repo] {
                ShareLink(item: setup) {
                    Label(L("Envoyer l'installateur vers mon PC"), systemImage: "square.and.arrow.up")
                }
            } else {
                Text(L("L'installateur Windows n'est pas encore publié.")).font(.ui(size: 14)).foregroundColor(.secondary)
            }
            Button { openURL(app.page) } label: {
                Label(L("Ouvrir la page GitHub"), systemImage: "safari")
            }
        }
    }

    var body: some View {
        List {
            ForEach(FaxelApps.catalog) { app in
                Section {
                    header(app)
                    actions(app)
                }
            }
            Section {
            } footer: {
                Text(L("Dans SideStore : Sources › + puis collez l'adresse. L'app se met ensuite à jour toute seule."))
            }
        }
        .task { await store.refresh() }
        .alert(L("Aucune version trouvée"), isPresented: Binding(get: { notFound != nil }, set: { if !$0 { notFound = nil } })) {
            Button(L("Ouvrir la page GitHub")) {
                if let app = notFound { openURL(FaxelApps.releases(app.repo)) }
            }
            Button(L("Fermer"), role: .cancel) {}
        } message: {
            Text(L("{app} n'a pas encore de version publiée, ou son dépôt GitHub est privé (GitHub répond alors « 404 »). Le dépôt doit être public et un build doit avoir réussi.", ["app": notFound?.name ?? ""]))
        }
        .navigationTitle(L("Nos applications"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// « Évaluer l'application » : note et avis, envoyés par e-mail, sur GitHub, ou partagés.
struct RateAppView: View {
    @Environment(\.openURL) private var openURL
    @AppStorage("myRating") private var stars = 0
    @State private var comment = ""

    private var subject: String { L("Avis sur {app} ({stars}/5)", ["app": FaxelApps.me, "stars": "\(stars)"]) }
    private var body_: String {
        let note = String(repeating: "★", count: stars) + String(repeating: "☆", count: 5 - stars)
        return note + "\n\n" + comment + "\n\n— " + FaxelApps.me + " " + FaxelApps.version + " · " + FaxelApps.device
    }

    private func encode(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&+=?#"))) ?? text
    }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 10) {
                    Spacer()
                    ForEach(1...5, id: \.self) { value in
                        Button {
                            stars = value
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        } label: {
                            Image(systemName: value <= stars ? "star.fill" : "star")
                                .font(.system(size: 32))
                                .foregroundColor(value <= stars ? .yellow : .secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L("{n} étoile(s)", ["n": "\(value)"]))
                    }
                    Spacer()
                }
                .padding(.vertical, 8)
                TextField(L("Ce que vous aimez, ce qui manque, un bug…"), text: $comment, axis: .vertical)
                    .lineLimit(4...10)
            } header: {
                Text(L("Votre note"))
            } footer: {
                Text(L("L'app n'est pas encore sur l'App Store : votre avis aide directement à l'améliorer."))
            }
            Section {
                Button {
                    if let url = URL(string: "mailto:\(FaxelApps.feedbackMail)?subject=\(encode(subject))&body=\(encode(body_))") { openURL(url) }
                } label: {
                    Label(L("Envoyer par e-mail"), systemImage: "envelope.fill")
                }
                Button {
                    let link = "https://github.com/\(FaxelApps.meRepo)/issues/new?title=\(encode(subject))&body=\(encode(body_))"
                    if let url = URL(string: link) { openURL(url) }
                } label: {
                    Label(L("Publier sur GitHub"), systemImage: "chevron.left.forwardslash.chevron.right")
                }
                ShareLink(item: subject + "\n\n" + body_) {
                    Label(L("Partager mon avis"), systemImage: "square.and.arrow.up")
                }
            }
            .disabled(stars == 0)
        }
        .navigationTitle(L("Évaluer l'application"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
