import SwiftUI
import UIKit

/// Les deux applications : celle-ci et sa sœur, à installer depuis SideStore ou GitHub.
enum FaxelApps {
    static let me = "Music"
    static let meRepo = "Faxelh/Music"
    static let other = "Cinevo"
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

/// « Nos applications » : installer l'autre app (SideStore, AltStore ou GitHub).
struct OtherAppView: View {
    @Environment(\.openURL) private var openURL
    @State private var copied = false

    private var sourceLink: String { FaxelApps.source(FaxelApps.otherRepo) }

    var body: some View {
        List {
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
                    let encoded = sourceLink.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? sourceLink
                    if let url = URL(string: "sidestore://source?url=" + encoded) {
                        openURL(url) { accepted in
                            if !accepted, let alt = URL(string: "altstore://source?url=" + encoded) { openURL(alt) }
                        }
                    }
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
                    openURL(FaxelApps.releases(FaxelApps.otherRepo))
                } label: {
                    Label(L("Télécharger sur GitHub (IPA et Android)"), systemImage: "arrow.down.circle")
                }
            } footer: {
                Text(L("Dans SideStore : Sources › + puis collez l'adresse. L'app se met ensuite à jour toute seule."))
            }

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
                    if let url = URL(string: "https://github.com/Faxelh/fremote/releases/latest/download/FRemote.ipa") { openURL(url) }
                } label: {
                    Label(L("Télécharger FRemote (iPhone)"), systemImage: "arrow.down.circle.fill")
                }
                Button {
                    if let url = URL(string: "https://github.com/Faxelh/fremote/releases") { openURL(url) }
                } label: {
                    Label(L("Page GitHub de FRemote"), systemImage: "safari")
                }
            } footer: {
                Text(L("Après le téléchargement, ouvrez FRemote.ipa avec SideStore (Partager › SideStore) ou Sideloadly. Au premier lancement, acceptez l'accès au réseau local."))
            }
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
