import Foundation

/// Sauvegarde et restauration de tout ce que vous avez construit dans Music :
/// favoris, playlists, nombres d'écoutes, temps d'écoute, classement des duels
/// et mesures des morceaux. Les fichiers audio ne sont pas dedans : seulement vos données.
enum MusicBackup {
    struct Package: Codable {
        var version = 1
        var date = Date().timeIntervalSince1970
        var favorites: [String] = []
        var hidden: [String] = []
        var playlists: [Playlist] = []
        var playCounts: [String: Int] = [:]
        var lastPlayed: [String: Double] = [:]
        var listenDays: [String: Double] = [:]
        var customArtwork: [String] = []
        var traits: [String: AudioTraits] = [:]
        var duelRatings: [String: Double] = [:]
        var duelSeen: [String: Int] = [:]
        var duelTotal: Int = 0
        /// Petit résumé lisible, utile avant de restaurer.
        var songCount: Int = 0
    }

    /// Écrit la sauvegarde dans un fichier à partager (Fichiers, AirDrop, mail…).
    static func export() -> URL? {
        let library = LibraryStore.shared
        var package = Package()
        package.favorites = Array(library.favorites)
        package.hidden = Array(library.hidden)
        package.customArtwork = Array(library.customArtwork)
        package.playlists = library.playlists
        package.playCounts = library.playCounts
        package.lastPlayed = library.lastPlayed
        package.listenDays = library.listenDays
        package.traits = AudioAnalysis.shared.traits
        package.duelRatings = DuelStore.shared.ratings
        package.duelSeen = DuelStore.shared.seen
        package.duelTotal = DuelStore.shared.total
        package.songCount = library.songs.count
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        guard let data = try? encoder.encode(package) else { return nil }
        let name = "Music-sauvegarde-" + MusicBackup.stamp() + ".json"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    /// Lit un fichier de sauvegarde sans rien changer (pour l'afficher avant de confirmer).
    static func read(_ url: URL) -> Package? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Package.self, from: data)
    }

    /// Remet les données en place. `merge` garde ce qui existe déjà et ajoute le reste.
    static func restore(_ package: Package, merge: Bool) {
        LibraryStore.shared.restore(package, merge: merge)
        AudioAnalysis.shared.restore(package.traits, merge: merge)
        DuelStore.shared.restore(ratings: package.duelRatings, seen: package.duelSeen,
                                 total: package.duelTotal, merge: merge)
    }

    private static func stamp() -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
