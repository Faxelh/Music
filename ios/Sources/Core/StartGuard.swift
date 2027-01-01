import SwiftUI
import UIKit

/// Démarrage protégé. Si Music se ferme deux fois de suite juste après l'ouverture, la troisième repart de
/// l'Accueil, sans rouvrir l'écran en cause. Aucun fichier ni réglage n'est touché.
final class StartGuard: ObservableObject {
    static let shared = StartGuard()
    @Published var notice = false

    private static let key = "startPending"
    private static let report = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("plantages.txt")

    /// Le tout premier geste de l'app, avant que les écrans se souviennent de leur place.
    static func begin() {
        NSSetUncaughtExceptionHandler { error in StartGuard.write(error) }
        let defaults = UserDefaults.standard
        let pending = defaults.integer(forKey: key)
        defaults.set(pending + 1, forKey: key)
        guard pending >= 2 else { return }
        for name in ["lastTab", "libraryPath", "homePath", "searchPath"] { defaults.removeObject(forKey: name) }
        defaults.set(1, forKey: key)
        shared.notice = true
    }

    /// Tout va bien : ouverte depuis assez longtemps, ou quittée normalement.
    static func calm() { UserDefaults.standard.set(0, forKey: key) }

    private static func write(_ error: NSException) {
        let text = "\(Date()) \(error.name.rawValue) \(error.reason ?? "")\n" + error.callStackSymbols.prefix(40).joined(separator: "\n") + "\n\n"
        let known = (try? String(contentsOf: report, encoding: .utf8)) ?? ""
        try? FileManager.default.createDirectory(at: report.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? String((known + text).suffix(100_000)).write(to: report, atomically: true, encoding: .utf8)
    }

    var details: String? {
        let text = try? String(contentsOf: StartGuard.report, encoding: .utf8)
        return text?.isEmpty == false ? text : nil
    }
}

struct StartNotice: ViewModifier {
    @ObservedObject private var start = StartGuard.shared

    func body(content: Content) -> some View {
        content.background(
            Color.clear.alert(L("Music a repris en douceur"), isPresented: $start.notice) {
                if let details = start.details { Button(L("Copier le rapport")) { UIPasteboard.general.string = details } }
                Button(L("OK"), role: .cancel) {}
            } message: {
                Text(L("Music s'était fermé deux fois de suite à l'ouverture. Il repart de l'Accueil. Vos morceaux, vos playlists et vos réglages sont intacts."))
            }
        )
    }
}
