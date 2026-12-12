import SwiftUI

/// Rangée « Ambiances » de l'onglet Découvrir : Music range vos morceaux par
/// tempo et par énergie, mesurés sur l'iPhone.
struct MoodsSection: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var player: AudioEngine
    @ObservedObject private var analysis = AudioAnalysis.shared
    @State private var detail: Mood?
    @State private var showTempo = false

    private var measuredCount: Int { library.songs.filter { analysis.measured(for: $0) != nil }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("Ambiances"))
                    .font(.system(size: 22, weight: .bold))
                Text(L("Rangées par tempo et par énergie, mesurés sur votre iPhone"))
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 16)

            if measuredCount < 4 {
                analysisCard
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(Mood.all) { mood in
                            Button {
                                let list = songs(for: mood)
                                guard !list.isEmpty else { return }
                                player.play(list, start: 0, shuffled: false)
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            } label: {
                                tile(mood)
                            }
                            .buttonStyle(BounceButtonStyle())
                            .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .contextMenu {
                                Button {
                                    detail = mood
                                } label: {
                                    Label(L("Voir les titres"), systemImage: "list.bullet")
                                }
                                Button {
                                    let list = songs(for: mood)
                                    guard !list.isEmpty else { return }
                                    _ = library.createPlaylist(mood.name, songs: list.map { $0.id })
                                    AppState.shared.show(L("Playlist « {name} » créée.", ["name": mood.name]), .ok)
                                } label: {
                                    Label(L("Enregistrer en playlist"), systemImage: "text.badge.plus")
                                }
                            }
                        }
                        nowTile
                        tempoTile
                        journeyTile(ascending: true)
                        journeyTile(ascending: false)
                    }
                    .padding(.horizontal, 16)
                }
                if analysis.running { progressLine }
            }
        }
        .sheet(item: $detail) { mood in
            MoodDetailView(mood: mood, songs: songs(for: mood))
                .environmentObject(library)
                .environmentObject(player)
        }
        .sheet(isPresented: $showTempo) {
            TempoView()
                .environmentObject(library)
                .environmentObject(player)
        }
    }

    private var analysisCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Music peut écouter vos morceaux pour en mesurer le tempo et l'énergie, puis les ranger par ambiance."))
                .font(.system(size: 14))
                .foregroundColor(.secondary)
            Text(L("Tout se passe sur votre iPhone : aucun morceau n'est envoyé sur Internet."))
                .font(.system(size: 12))
                .foregroundColor(.secondary)
            if analysis.running {
                progressLine
            } else {
                Button {
                    analysis.analyzeAll(library.songs)
                } label: {
                    Label(L("Analyser ma bibliothèque"), systemImage: "waveform.badge.magnifyingglass")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .disabled(library.songs.isEmpty)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(.secondarySystemBackground)))
        .padding(.horizontal, 16)
    }

    private var progressLine: some View {
        VStack(alignment: .leading, spacing: 6) {
            ProgressView(value: analysis.progress)
            HStack {
                Text(L("Analyse en cours… {count} morceau(x) restant(s)", ["count": "\(analysis.remaining)"]))
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                Spacer()
                Button(L("Arrêter")) { analysis.cancel() }
                    .font(.system(size: 12, weight: .semibold))
            }
        }
        .padding(.horizontal, 16)
    }

    /// « Pour maintenant » : l'ambiance qui va avec l'heure, mêlée de vos habitudes.
    private var nowTile: some View {
        let mood = AudioAnalysis.moodForNow()
        return Button {
            let list = AudioAnalysis.shared.rightNow(
                from: library.songs,
                favourites: library.favorites,
                plays: library.playCounts
            )
            guard !list.isEmpty else { return }
            player.play(list, start: 0, shuffled: false)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.system(size: 20, weight: .bold))
                Spacer(minLength: 0)
                Text(L("Pour maintenant"))
                    .font(.system(size: 17, weight: .bold))
                Text(mood.name)
                    .font(.system(size: 12))
                    .opacity(0.9)
                    .lineLimit(2)
            }
            .foregroundColor(.white)
            .padding(14)
            .frame(width: 172, height: 132, alignment: .leading)
            .background(LinearGradient(colors: mood.colors.map { Color(hex: $0) },
                                       startPoint: .topLeading, endPoint: .bottomTrailing))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(BounceButtonStyle())
    }

    /// Parcours : une file dont le tempo monte ou redescend par petits pas, comme un DJ.
    private func journeyTile(ascending: Bool) -> some View {
        Button {
            let list = AudioAnalysis.shared.journey(from: library.songs, ascending: ascending)
            guard !list.isEmpty else { return }
            player.play(list, start: 0, shuffled: false)
            if !ascending {
                // Endormissement : la lecture s'arrête doucement au bout d'une heure.
                player.setSleepTimer(minutes: 60)
            }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: ascending ? "chart.line.uptrend.xyaxis" : "moon.zzz.fill")
                    .font(.system(size: 20, weight: .bold))
                Spacer(minLength: 0)
                Text(ascending ? L("Montée en puissance") : L("Endormissement"))
                    .font(.system(size: 17, weight: .bold))
                Text(ascending ? L("Le tempo monte, titre après titre")
                               : L("Le tempo redescend, puis pause au bout d'une heure"))
                    .font(.system(size: 12))
                    .opacity(0.9)
                    .lineLimit(3)
            }
            .foregroundColor(.white)
            .padding(14)
            .frame(width: 172, height: 132, alignment: .leading)
            .background(
                LinearGradient(
                    colors: ascending ? [Color(hex: "FF7319"), Color(hex: "E62633")]
                                      : [Color(hex: "2C3159"), Color(hex: "11131F")],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(BounceButtonStyle())
    }

    private var tempoTile: some View {
        Button {
            showTempo = true
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: "metronome.fill")
                    .font(.system(size: 20, weight: .bold))
                Spacer(minLength: 0)
                Text(L("Par tempo"))
                    .font(.system(size: 17, weight: .bold))
                Text(L("Du plus lent au plus rapide"))
                    .font(.system(size: 12))
                    .opacity(0.9)
                    .lineLimit(2)
            }
            .foregroundColor(.white)
            .padding(14)
            .frame(width: 172, height: 132, alignment: .leading)
            .background(LinearGradient(colors: [Color(hex: "4D5980"), Color(hex: "26334D")],
                                       startPoint: .topLeading, endPoint: .bottomTrailing))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(BounceButtonStyle())
    }

    private func tile(_ mood: Mood) -> some View {
        let list = songs(for: mood)
        return VStack(alignment: .leading, spacing: 4) {
            Image(systemName: mood.icon)
                .font(.system(size: 20, weight: .bold))
            Spacer(minLength: 0)
            Text(mood.name)
                .font(.system(size: 17, weight: .bold))
                .lineLimit(1)
            Text(list.isEmpty ? mood.subtitle : L("{count} titre(s)", ["count": "\(list.count)"]))
                .font(.system(size: 12))
                .opacity(0.9)
                .lineLimit(2)
        }
        .foregroundColor(.white)
        .padding(14)
        .frame(width: 172, height: 132, alignment: .leading)
        .background(LinearGradient(colors: mood.colors.map { Color(hex: $0) },
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    /// Les morceaux qui collent le mieux à l'ambiance (les mieux notés d'abord).
    private func songs(for mood: Mood) -> [Song] {
        let analysis = AudioAnalysis.shared
        let scored = library.songs.compactMap { song -> (Song, Double)? in
            guard let traits = analysis.measured(for: song) else { return nil }
            let score = mood.score(traits)
            return score > 0.5 ? (song, score) : nil
        }
        return scored.sorted { $0.1 > $1.1 }.prefix(60).map { $0.0 }
    }
}

/// La liste des titres d'une ambiance.
struct MoodDetailView: View {
    let mood: Mood
    let songs: [Song]
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var player: AudioEngine
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var analysis = AudioAnalysis.shared

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        player.play(songs, start: 0, shuffled: false)
                        dismiss()
                    } label: {
                        Label(L("Écouter"), systemImage: "play.fill")
                    }
                    .disabled(songs.isEmpty)
                }
                ForEach(songs) { song in
                    Button {
                        if let index = songs.firstIndex(where: { $0.id == song.id }) {
                            player.play(songs, start: index, shuffled: false)
                            dismiss()
                        }
                    } label: {
                        HStack(spacing: 12) {
                            SongArtwork(song: song, size: 44, radius: 8)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(song.title).font(.system(size: 15, weight: .medium)).lineLimit(1)
                                Text(song.displayArtist).font(.system(size: 12)).foregroundColor(.secondary).lineLimit(1)
                            }
                            Spacer()
                            if let traits = analysis.measured(for: song), traits.bpm > 0 {
                                Text(L("{bpm} BPM", ["bpm": "\(Int(traits.bpm.rounded()))"]))
                                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .navigationTitle(mood.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Fermer")) { dismiss() } }
            }
        }
    }
}

/// Les morceaux rangés par vitesse (battements par minute).
struct TempoView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var player: AudioEngine
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var analysis = AudioAnalysis.shared

    private struct TempoGroup: Identifiable {
        let id: String
        let name: String
        let songs: [Song]
    }

    private var groups: [TempoGroup] {
        var slow: [Song] = []
        var easy: [Song] = []
        var fast: [Song] = []
        var veryFast: [Song] = []
        for song in library.songs {
            guard let traits = analysis.measured(for: song), traits.bpm > 0 else { continue }
            switch traits.bpm {
            case ..<90: slow.append(song)
            case ..<120: easy.append(song)
            case ..<150: fast.append(song)
            default: veryFast.append(song)
            }
        }
        func sorted(_ list: [Song]) -> [Song] {
            list.sorted { (analysis.measured(for: $0)?.bpm ?? 0) < (analysis.measured(for: $1)?.bpm ?? 0) }
        }
        return [
            TempoGroup(id: "slow", name: L("Lent (moins de 90 BPM)"), songs: sorted(slow)),
            TempoGroup(id: "easy", name: L("Modéré (90 à 120 BPM)"), songs: sorted(easy)),
            TempoGroup(id: "fast", name: L("Rapide (120 à 150 BPM)"), songs: sorted(fast)),
            TempoGroup(id: "very", name: L("Très rapide (plus de 150 BPM)"), songs: sorted(veryFast)),
        ].filter { !$0.songs.isEmpty }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(groups) { group in
                    Section(group.name) {
                        Button {
                            player.play(group.songs, start: 0, shuffled: false)
                            dismiss()
                        } label: {
                            Label(L("Écouter ce groupe"), systemImage: "play.fill")
                        }
                        ForEach(group.songs.prefix(40)) { song in
                            HStack(spacing: 12) {
                                SongArtwork(song: song, size: 40, radius: 8)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(song.title).font(.system(size: 15)).lineLimit(1)
                                    Text(song.displayArtist).font(.system(size: 12)).foregroundColor(.secondary).lineLimit(1)
                                }
                                Spacer()
                                Text("\(Int((analysis.measured(for: song)?.bpm ?? 0).rounded()))")
                                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                                    .foregroundColor(.secondary)
                            }
                            .contentShape(Rectangle())
                            .onTapGesture {
                                if let index = group.songs.firstIndex(where: { $0.id == song.id }) {
                                    player.play(group.songs, start: index, shuffled: false)
                                    dismiss()
                                }
                            }
                        }
                    }
                }
                if groups.isEmpty {
                    Text(L("Analysez d'abord votre bibliothèque depuis Découvrir."))
                        .foregroundColor(.secondary)
                }
            }
            .navigationTitle(L("Par tempo"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Fermer")) { dismiss() } }
            }
        }
    }
}
