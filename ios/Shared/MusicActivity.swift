import ActivityKit
import AppIntents
import Foundation

/// Panneau Music sur l'écran verrouillé (Activité en direct) : partagé par l'app et le widget.
@available(iOS 16.1, *)
struct MusicActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var title: String
        var artist: String
        var playing: Bool
        var favorite: Bool
        var shuffle: Bool
        /// « off », « all » ou « one ».
        var repeatMode: String
    }
}

/// Lien entre les boutons du panneau et le lecteur : l'app le remplit au démarrage.
/// (Dans le widget il reste vide : les boutons s'exécutent dans l'app.)
enum MusicActivityBridge {
    static var handle: ((String) -> Void)?
}

/// Un bouton du panneau : favori, aléatoire, répéter, précédent, lecture, suivant.
@available(iOS 17.0, *)
struct MusicControlIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Music"
    static var openAppWhenRun = false

    @Parameter(title: "Action")
    var action: String

    init() {
        action = ""
    }

    init(action: String) {
        self.action = action
    }

    func perform() async throws -> some IntentResult {
        let name = action
        await MainActor.run { MusicActivityBridge.handle?(name) }
        return .result()
    }
}
