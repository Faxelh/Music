import SwiftUI
import UIKit

/// Les deux applications : celle-ci et sa sœur, à installer depuis SideStore ou GitHub.
enum FaxelApps {
    static let me = "Music"
    static let meRepo = "Faxelh/Music"
    static let other = "Cinevo"
    static let remoteRepo = "Faxelh/fremote"
    static let otherRepo = "Faxelh/Cinevo"
    /// Adresse des avis par e-mail.
    static let feedbackMail = "kwadioh@gmail.com"

    static func source(_ repo: String) -> String { "https://github.com/\(repo)/releases/download/ios-source/source.json" }
    static func releases(_ repo: String) -> URL { URL(string: "https://github.com/\(repo)/releases")! }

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
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let releases = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
        for release in releases where (release["draft"] as? Bool) != true {
            for asset in release["assets"] as? [[String: Any]] ?? [] {
                if let name = asset["name"] as? String, name.lowercased().hasSuffix(suffix),
                   let link = asset["browser_download_url"] as? String, let url = URL(string: link) { return url }
            }
        }
        return nil
    }
}

/// « Nos applications » : installer l'autre app (SideStore, AltStore ou GitHub).
struct OtherAppView: View {
    @Environment(\.openURL) private var openURL
    @State private var copied = false
    @State private var remoteCopied = false
    @State private var searching: String?
    @State private var notFound: String?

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
    private func downloadLatest(repo: String, name: String) {
        guard searching == nil else { return }
        searching = repo
        Task {
            let url = await ReleaseFinder.latestAsset(repo: repo, suffix: ".ipa")
            await MainActor.run {
                searching = nil
                if let url { openURL(url) } else { notFound = name }
            }
        }
    }

    private var sourceLink: String { FaxelApps.source(FaxelApps.otherRepo) }

    @ViewBuilder
    private var otherSections: some View {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: "play.rectangle.fill")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 64, height: 64)
                        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(LinearGradient(colors: [Color.cyan, Color.blue], startPoint: .topLeading, endPoint: .bottomTrailing)))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(FaxelApps.other).font(.ui(size: 20, weight: .bold))
                        Text(L("Vos vidéos et séries hors ligne : téléchargement, sous-titres IA, doublage et plus.")).font(.ui(size: 14)).foregroundColor(.secondary)
                    }
                }
                .padding(.vertical, 6)
            }
            Section {
                Button {
                    addSource(sourceLink)
                } label: {
                    Label(L("Ajouter à SideStore"), systemImage: "plus.app.fill")
                }
                Button {
                    UIPasteboard.general.string = sourceLink
                    copied = true
                } label: {
                    Label(copied ? L("Adresse copiée") : L("Copier l'adresse de la source"), systemImage: copied ? "checkmark.circle.fill" : "doc.on.doc")
                }
                Button {
                    downloadLatest(repo: FaxelApps.otherRepo, name: FaxelApps.other)
                } label: {
                    Label(searching == FaxelApps.otherRepo ? L("Recherche de la dernière version…") : L("Télécharger le dernier IPA"), systemImage: "arrow.down.circle")
                }
                .disabled(searching != nil)
                Button {
                    openURL(FaxelApps.releases(FaxelApps.otherRepo))
                } label: {
                    Label(L("Page GitHub (IPA et Android)"), systemImage: "safari")
                }
            } footer: {
                Text(L("Dans SideStore : Sources › + puis collez l'adresse. L'app se met ensuite à jour toute seule."))
            }

    }

    @ViewBuilder
    private var remoteSection: some View {
            // FRemote : télécommande Google TV / Android TV, du même auteur.
            Section {
                HStack(spacing: 14) {
                    Image(systemName: "av.remote.fill")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 64, height: 64)
                        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(LinearGradient(colors: [Color.orange, Color.red], startPoint: .topLeading, endPoint: .bottomTrailing)))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("FRemote").font(.ui(size: 20, weight: .bold))
                        Text(L("Télécommande Google TV et Android TV : croix, clavier, pavé tactile, lanceur d'apps. Rien à installer sur la télé.")).font(.ui(size: 14)).foregroundColor(.secondary)
                    }
                }
                .padding(.vertical, 6)
                Button {
                    addSource(FaxelApps.source(FaxelApps.remoteRepo))
                } label: {
                    Label(L("Ajouter FRemote à SideStore"), systemImage: "plus.app.fill")
                }
                Button {
                    UIPasteboard.general.string = FaxelApps.source(FaxelApps.remoteRepo)
                    remoteCopied = true
                } label: {
                    Label(remoteCopied ? L("Adresse copiée") : L("Copier l'adresse de la source"), systemImage: remoteCopied ? "checkmark.circle.fill" : "doc.on.doc")
                }
                Button {
                    downloadLatest(repo: FaxelApps.remoteRepo, name: "FRemote")
                } label: {
                    Label(searching == FaxelApps.remoteRepo ? L("Recherche de la dernière version…") : L("Télécharger FRemote (iPhone)"), systemImage: "arrow.down.circle.fill")
                }
                .disabled(searching != nil)
                Button {
                    openURL(FaxelApps.releases(FaxelApps.remoteRepo))
                } label: {
                    Label(L("Page GitHub de FRemote"), systemImage: "safari")
                }
            } footer: {
                Text(L("Avec la source SideStore, FRemote s'installe et se met à jour tout seul. Au premier lancement, acceptez l'accès au réseau local."))
            }
    }

    var body: some View {
        List {
            // Ordre alphabétique des applications.
            if FaxelApps.other.localizedCaseInsensitiveCompare("FRemote") == .orderedAscending {
                otherSections
                remoteSection
            } else {
                remoteSection
                otherSections
            }
        }
        .alert(L("Aucune version trouvée"), isPresented: Binding(get: { notFound != nil }, set: { if !$0 { notFound = nil } })) {
            Button(L("Ouvrir la page GitHub")) {
                let repo = notFound == "FRemote" ? FaxelApps.remoteRepo : FaxelApps.otherRepo
                openURL(FaxelApps.releases(repo))
            }
            Button(L("Fermer"), role: .cancel) {}
        } message: {
            Text(L("{app} n'a pas encore de version publiée, ou son dépôt GitHub est privé (GitHub répond alors « 404 »). Le dépôt doit être public et un build doit avoir réussi.", ["app": notFound ?? ""]))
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
