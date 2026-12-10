import SwiftUI

/// Entretien de la bibliothèque : copies en double (même titre, même artiste, même durée) et
/// quelques chiffres pour repérer les morceaux mal renseignés.
struct LibraryCleanupView: View {
    @EnvironmentObject var library: LibraryStore
    @State private var confirmAll = false
    @State private var groups: [[Song]] = []

    /// La copie à garder : un fichier de Music plutôt que la musique de l'iPhone, puis la plus lourde.
    private static func best(_ group: [Song]) -> Song {
        group.sorted { first, second in
            if first.isIpod != second.isIpod { return !first.isIpod }
            return first.size > second.size
        }[0]
    }

    private var extraCopies: [Song] {
        groups.flatMap { group in
            let keep = LibraryCleanupView.best(group)
            return group.filter { $0.id != keep.id }
        }
    }

    private func rebuild() {
        var buckets: [String: [Song]] = [:]
        for song in library.songs {
            let key = song.title.lowercased().trimmingCharacters(in: .whitespaces) + "|" + song.displayArtist.lowercased()
            buckets[key, default: []].append(song)
        }
        var result: [[Song]] = []
        for list in buckets.values where list.count > 1 {
            // Une même chanson : durées proches (2 s).
            let sorted = list.sorted { $0.duration < $1.duration }
            var current: [Song] = []
            for song in sorted {
                if let last = current.last, song.duration - last.duration > 2 {
                    if current.count > 1 { result.append(current) }
                    current = []
                }
                current.append(song)
            }
            if current.count > 1 { result.append(current) }
        }
        groups = result.sorted { $0[0].title.localizedCaseInsensitiveCompare($1[0].title) == .orderedAscending }
    }

    var body: some View {
        List {
            Section {
                stat(L("Morceaux"), "\(library.songs.count)", "music.note")
                stat(L("Sans pochette"), "\(library.songs.filter { !$0.hasArtwork }.count)", "photo")
                stat(L("Artiste inconnu"), "\(library.songs.filter { $0.artist == nil }.count)", "person.crop.circle.badge.questionmark")
            } header: {
                Text(L("État de la bibliothèque"))
            }

            Section {
                if groups.isEmpty {
                    Label(L("Aucun doublon trouvé."), systemImage: "checkmark.seal.fill")
                        .foregroundColor(.green)
                } else {
                    ForEach(groups.indices, id: \.self) { index in
                        groupRow(groups[index])
                    }
                }
            } header: {
                Text(L("Doublons"))
            } footer: {
                if !groups.isEmpty {
                    Text(L("Music garde la meilleure copie de chaque morceau : le fichier de Music plutôt que celui de l'iPhone, puis le plus lourd."))
                }
            }

            if !extraCopies.isEmpty {
                Section {
                    Button(role: .destructive) { confirmAll = true } label: {
                        Label(L("Supprimer {count} copie(s)", ["count": "\(extraCopies.count)"]), systemImage: "trash")
                    }
                }
            }
        }
        .navigationTitle(L("Nettoyer la bibliothèque"))
        .navigationBarTitleDisplayMode(.inline)
        .miniPlayerInset()
        .onAppear { rebuild() }
        .onChange(of: library.songs.count) { _ in rebuild() }
        .confirmationDialog(L("Supprimer les copies en double ?"), isPresented: $confirmAll, titleVisibility: .visible) {
            Button(L("Supprimer {count} copie(s)", ["count": "\(extraCopies.count)"]), role: .destructive) {
                library.deleteMany(extraCopies)
            }
            Button(L("Annuler"), role: .cancel) {}
        } message: {
            Text(L("Les fichiers en double seront supprimés définitivement. Une copie de chaque morceau est conservée."))
        }
    }

    private func stat(_ title: String, _ value: String, _ icon: String) -> some View {
        HStack {
            Label(title, systemImage: icon)
            Spacer()
            Text(value).foregroundColor(.secondary).monospacedDigit()
        }
    }

    private func groupRow(_ group: [Song]) -> some View {
        let keep = LibraryCleanupView.best(group)
        return DisclosureGroup {
            ForEach(group) { song in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(song.folder).font(.system(size: 13, weight: .medium)).lineLimit(1)
                        Text(ByteCountFormatter.string(fromByteCount: Int64(song.size), countStyle: .file))
                            .font(.system(size: 11)).foregroundColor(.secondary)
                    }
                    Spacer()
                    if song.id == keep.id {
                        Text(L("Gardée")).font(.system(size: 11, weight: .bold)).foregroundColor(.green)
                    }
                }
            }
            Button(role: .destructive) {
                library.deleteMany(group.filter { $0.id != keep.id })
            } label: {
                Label(L("Supprimer les autres copies"), systemImage: "trash")
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(keep.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                Text(L("{count} copies · {artist}", ["count": "\(group.count)", "artist": keep.displayArtist]))
                    .font(.system(size: 12)).foregroundColor(.secondary).lineLimit(1)
            }
        }
    }
}
