import SwiftUI
import UIKit

/// Les trois jeux et outils de l'onglet Découvrir.
enum MusicGame: String, Identifiable {
    case duel, blind, recap
    var id: String { rawValue }
}

/// Met le lecteur principal en pause pendant un jeu, puis le relance à la fermeture s'il jouait.
private struct PausesPlayer: ViewModifier {
    @EnvironmentObject var player: AudioEngine
    @State private var wasPlaying = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                wasPlaying = player.isPlaying
                if wasPlaying { player.pause() }
            }
            .onDisappear {
                if wasPlaying { player.resume() }
            }
    }
}

private extension View {
    func pausesPlayer() -> some View { modifier(PausesPlayer()) }
}

// MARK: - Duel

struct DuelView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var player: AudioEngine
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = DuelStore.shared
    @StateObject private var snippet = SnippetPlayer()
    @State private var pair: [Song] = []
    @State private var chosen: String?
    @State private var showRanking = false

    private var pool: [Song] { library.songs.filter { GameSongs.playable($0) } }

    var body: some View {
        NavigationStack {
            Group {
                if pool.count < 2 {
                    EmptyState(icon: "bolt.horizontal.circle", title: L("Pas assez de morceaux"),
                               subtitle: L("Ajoutez au moins deux morceaux pour lancer un duel."))
                } else {
                    VStack(spacing: 18) {
                        Text(L("Lequel préférez-vous ?"))
                            .font(.system(size: 24, weight: .bold))
                            .padding(.top, 6)
                        Text(L("Touchez le morceau que vous préférez. Votre classement se construit à chaque duel."))
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                        ForEach(pair) { song in card(song) }
                        HStack(spacing: 12) {
                            Button {
                                snippet.stop()
                                next()
                            } label: {
                                Label(L("Passer"), systemImage: "forward.fill")
                            }
                            .buttonStyle(.bordered)
                            Text(L("{count} duel(s)", ["count": "\(store.total)"]))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding()
                }
            }
            .navigationTitle(L("Duel de morceaux"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Fermer")) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        snippet.stop()
                        showRanking = true
                    } label: {
                        Label(L("Classement"), systemImage: "list.number")
                    }
                    .disabled(store.total == 0)
                }
            }
            .sheet(isPresented: $showRanking) {
                DuelRankingView()
                    .environmentObject(library)
                    .environmentObject(player)
            }
        }
        .pausesPlayer()
        .onAppear { if pair.isEmpty { next() } }
        .onDisappear { snippet.stop() }
    }

    private func card(_ song: Song) -> some View {
        let isChosen = chosen == song.id
        return HStack(spacing: 14) {
            SongArtwork(song: song, size: 84, radius: 14)
            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .font(.system(size: 17, weight: .semibold))
                    .lineLimit(2)
                Text(song.displayArtist)
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Button {
                if snippet.playingID == song.id { snippet.stop() } else { snippet.play(song, seconds: 10) }
            } label: {
                Image(systemName: snippet.playingID == song.id ? "stop.circle.fill" : "play.circle.fill")
                    .font(.system(size: 34))
            }
            .buttonStyle(.plain)
            .foregroundColor(.accentColor)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(.secondarySystemBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.accentColor, lineWidth: isChosen ? 3 : 0)
        )
        .scaleEffect(isChosen ? 1.03 : 1)
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onTapGesture { choose(song) }
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isChosen)
    }

    private func choose(_ song: Song) {
        guard chosen == nil, let other = pair.first(where: { $0.id != song.id }) else { return }
        chosen = song.id
        snippet.stop()
        store.record(winner: song, loser: other)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { next() }
    }

    private func next() {
        withAnimation(.easeInOut(duration: 0.25)) {
            chosen = nil
            pair = store.nextPair(from: pool) ?? []
        }
    }
}

struct DuelRankingView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var player: AudioEngine
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = DuelStore.shared
    @State private var confirmReset = false
    @State private var created = false

    var body: some View {
        let ranked = store.ranking(in: library.songs)
        NavigationStack {
            List {
                if ranked.isEmpty {
                    Text(L("Faites quelques duels pour voir votre classement."))
                        .foregroundColor(.secondary)
                } else {
                    Section {
                        Button {
                            player.play(Array(ranked.prefix(30)), start: 0, shuffled: false)
                            dismiss()
                        } label: {
                            Label(L("Écouter le classement"), systemImage: "play.fill")
                        }
                        Button {
                            _ = library.createPlaylist(L("Top duel"), songs: ranked.prefix(20).map { $0.id })
                            created = true
                        } label: {
                            Label(created ? L("Playlist créée") : L("Créer une playlist « Top duel »"),
                                  systemImage: created ? "checkmark.circle.fill" : "text.badge.plus")
                        }
                        .disabled(created)
                    }
                    Section(L("Votre top")) {
                        ForEach(Array(ranked.prefix(30).enumerated()), id: \.element.id) { offset, song in
                            HStack(spacing: 12) {
                                Text("\(offset + 1)")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundColor(offset < 3 ? .accentColor : .secondary)
                                    .frame(width: 26)
                                SongArtwork(song: song, size: 44, radius: 8)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(song.title).font(.system(size: 15, weight: .medium)).lineLimit(1)
                                    Text(song.displayArtist).font(.system(size: 12)).foregroundColor(.secondary).lineLimit(1)
                                }
                                Spacer()
                                Text("\(Int(store.rating(song.id).rounded()))")
                                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    Section {
                        Button(role: .destructive) { confirmReset = true } label: {
                            Label(L("Réinitialiser le classement"), systemImage: "arrow.counterclockwise")
                        }
                    }
                }
            }
            .navigationTitle(L("Classement"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Fermer")) { dismiss() } }
            }
            .confirmationDialog(L("Effacer tout le classement ?"), isPresented: $confirmReset, titleVisibility: .visible) {
                Button(L("Réinitialiser"), role: .destructive) { store.reset() }
                Button(L("Annuler"), role: .cancel) {}
            }
        }
    }
}

// MARK: - Blind test

struct BlindTestView: View {
    @EnvironmentObject var library: LibraryStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var snippet = SnippetPlayer()

    private enum Phase { case intro, question, finished }
    private enum Level: Int, CaseIterable, Identifiable {
        case easy = 12, normal = 8, hard = 4
        var id: Int { rawValue }
        var title: String {
            switch self {
            case .easy: return L("Facile")
            case .normal: return L("Normal")
            case .hard: return L("Difficile")
            }
        }
        var multiplier: Int { self == .easy ? 1 : (self == .normal ? 2 : 3) }
    }

    @State private var phase: Phase = .intro
    @State private var level: Level = .normal
    @State private var questions: [QuizQuestion] = []
    @State private var index = 0
    @State private var answer: Song?
    @State private var score = 0
    @State private var streak = 0
    @State private var bestStreak = 0
    @State private var missed: [Song] = []
    @State private var pulse = false

    private var pool: [Song] { library.songs.filter { GameSongs.playable($0) } }
    private let total = 10

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .intro: intro
                case .question: question
                case .finished: finished
                }
            }
            .navigationTitle(L("Devinez le titre"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Fermer")) {
                        snippet.stop()
                        dismiss()
                    }
                }
            }
        }
        .pausesPlayer()
        .onDisappear { snippet.stop() }
    }

    private var intro: some View {
        VStack(spacing: 18) {
            Image(systemName: "ear.fill")
                .font(.system(size: 54))
                .foregroundColor(.accentColor)
                .padding(.top, 30)
            Text(L("Blind test sur votre bibliothèque"))
                .font(.system(size: 24, weight: .bold))
                .multilineTextAlignment(.center)
            Text(L("Dix extraits au hasard dans vos morceaux. Retrouvez le bon titre parmi quatre."))
                .font(.system(size: 14))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            Picker("", selection: $level) {
                ForEach(Level.allCases) { item in
                    Text(L("{level} · {seconds} s", ["level": item.title, "seconds": "\(item.rawValue)"])).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            if pool.count < 4 {
                Text(L("Il faut au moins quatre morceaux pour jouer."))
                    .font(.system(size: 13))
                    .foregroundColor(.orange)
            }
            Button {
                start()
            } label: {
                Label(L("Commencer"), systemImage: "play.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
            .disabled(pool.count < 4)
            Spacer()
        }
    }

    private var question: some View {
        let current = questions[min(index, questions.count - 1)]
        return VStack(spacing: 16) {
            HStack {
                Text(L("Question {n} sur {total}", ["n": "\(index + 1)", "total": "\(questions.count)"]))
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Label("\(score)", systemImage: "star.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.yellow)
                if streak > 1 {
                    Label("\(streak)", systemImage: "flame.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.orange)
                }
            }
            ProgressView(value: Double(index), total: Double(questions.count))
            ZStack {
                if let answer = answer {
                    VStack(spacing: 8) {
                        SongArtwork(song: current.song, size: 130, radius: 18)
                        Text(current.song.title).font(.system(size: 17, weight: .bold)).lineLimit(2).multilineTextAlignment(.center)
                        Text(current.song.displayArtist).font(.system(size: 14)).foregroundColor(.secondary)
                        Text(answer.id == current.song.id ? L("Bonne réponse !") : L("Raté…"))
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(answer.id == current.song.id ? .green : .red)
                    }
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "waveform")
                            .font(.system(size: 64))
                            .foregroundColor(.accentColor)
                            .scaleEffect(pulse ? 1.12 : 0.92)
                            .animation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true), value: pulse)
                        Button {
                            snippet.play(current.song, seconds: Double(level.rawValue), fraction: current.fraction)
                        } label: {
                            Label(L("Réécouter"), systemImage: "arrow.counterclockwise")
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
            .frame(height: 210)
            ForEach(current.options) { option in
                Button {
                    choose(option, in: current)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(option.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                            Text(option.displayArtist).font(.system(size: 12)).foregroundColor(.secondary).lineLimit(1)
                        }
                        Spacer()
                        if answer != nil {
                            if option.id == current.song.id {
                                Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                            } else if option.id == answer?.id {
                                Image(systemName: "xmark.circle.fill").foregroundColor(.red)
                            }
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(.secondarySystemBackground)))
                }
                .buttonStyle(.plain)
                .disabled(answer != nil)
            }
            if answer != nil {
                Button {
                    advance()
                } label: {
                    Text(index + 1 >= questions.count ? L("Voir le résultat") : L("Suivant"))
                        .font(.system(size: 16, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
            }
            Spacer(minLength: 0)
        }
        .padding()
        .onAppear { pulse = true }
    }

    private var finished: some View {
        ScrollView {
            VStack(spacing: 14) {
                Image(systemName: "trophy.fill")
                    .font(.system(size: 52))
                    .foregroundColor(.yellow)
                    .padding(.top, 20)
                Text(L("{score} sur {total}", ["score": "\(correctCount)", "total": "\(questions.count)"]))
                    .font(.system(size: 34, weight: .bold))
                Text(verdict)
                    .font(.system(size: 15))
                    .foregroundColor(.secondary)
                HStack(spacing: 24) {
                    VStack {
                        Text("\(score)").font(.system(size: 22, weight: .bold))
                        Text(L("points")).font(.system(size: 12)).foregroundColor(.secondary)
                    }
                    VStack {
                        Text("\(bestStreak)").font(.system(size: 22, weight: .bold))
                        Text(L("meilleure série")).font(.system(size: 12)).foregroundColor(.secondary)
                    }
                }
                if !missed.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L("À réécouter"))
                            .font(.system(size: 17, weight: .bold))
                        ForEach(missed) { song in
                            HStack(spacing: 10) {
                                SongArtwork(song: song, size: 40, radius: 8)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(song.title).font(.system(size: 14, weight: .medium)).lineLimit(1)
                                    Text(song.displayArtist).font(.system(size: 12)).foregroundColor(.secondary).lineLimit(1)
                                }
                                Spacer()
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 8)
                }
                Button {
                    start()
                } label: {
                    Label(L("Rejouer"), systemImage: "arrow.clockwise")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .padding(.top, 10)
            }
            .padding()
        }
    }

    private var correctCount: Int { questions.count - missed.count }

    private var verdict: String {
        let ratio = Double(correctCount) / Double(max(1, questions.count))
        if ratio >= 0.9 { return L("Oreille d'or : vous connaissez votre musique par cœur.") }
        if ratio >= 0.6 { return L("Belle oreille ! Encore un effort pour le sans-faute.") }
        if ratio >= 0.3 { return L("Pas mal. Réécoutez les titres ratés et retentez.") }
        return L("Votre bibliothèque garde encore des mystères.")
    }

    private func start() {
        snippet.stop()
        questions = BlindTest.questions(from: pool, count: total)
        guard !questions.isEmpty else { return }
        index = 0
        score = 0
        streak = 0
        bestStreak = 0
        missed = []
        answer = nil
        phase = .question
        playCurrent()
    }

    private func playCurrent() {
        guard index < questions.count else { return }
        let current = questions[index]
        snippet.play(current.song, seconds: Double(level.rawValue), fraction: current.fraction)
    }

    private func choose(_ option: Song, in question: QuizQuestion) {
        guard answer == nil else { return }
        answer = option
        snippet.stop()
        if option.id == question.song.id {
            streak += 1
            bestStreak = max(bestStreak, streak)
            score += 100 * level.multiplier + min(streak, 5) * 10
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            streak = 0
            missed.append(question.song)
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }

    private func advance() {
        answer = nil
        if index + 1 >= questions.count {
            phase = .finished
        } else {
            index += 1
            playCurrent()
        }
    }
}

// MARK: - Récap à partager

private struct RecapData {
    var title: String
    var minutes: Double
    var plays: Int
    var streak: Int
    var topArtist: String?
    var topSongs: [(String, String)]
}

private struct RecapCard: View {
    let data: RecapData

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Image(systemName: "music.note.list")
                Text(L("Mon récap Music")).fontWeight(.bold)
                Spacer()
                Text(data.title).font(.system(size: 13, weight: .semibold)).opacity(0.85)
            }
            .font(.system(size: 17))
            VStack(alignment: .leading, spacing: 2) {
                Text(formatted(data.minutes))
                    .font(.system(size: 54, weight: .heavy))
                Text(L("d'écoute")).font(.system(size: 15, weight: .medium)).opacity(0.85)
            }
            HStack(spacing: 28) {
                VStack(alignment: .leading) {
                    Text("\(data.plays)").font(.system(size: 24, weight: .bold))
                    Text(L("écoutes")).font(.system(size: 12)).opacity(0.85)
                }
                VStack(alignment: .leading) {
                    Text("\(data.streak)").font(.system(size: 24, weight: .bold))
                    Text(data.streak > 1 ? L("jours de suite") : L("jour de suite")).font(.system(size: 12)).opacity(0.85)
                }
            }
            if let artist = data.topArtist {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Artiste n°1")).font(.system(size: 12)).opacity(0.85)
                    Text(artist).font(.system(size: 22, weight: .bold)).lineLimit(1)
                }
            }
            if !data.topSongs.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L("Mes titres")).font(.system(size: 12)).opacity(0.85)
                    ForEach(Array(data.topSongs.enumerated()), id: \.offset) { offset, song in
                        HStack(spacing: 10) {
                            Text("\(offset + 1)")
                                .font(.system(size: 14, weight: .heavy))
                                .frame(width: 26, height: 26)
                                .background(Circle().fill(Color.white.opacity(0.25)))
                            VStack(alignment: .leading, spacing: 0) {
                                Text(song.0).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                                Text(song.1).font(.system(size: 12)).opacity(0.8).lineLimit(1)
                            }
                        }
                    }
                }
            }
        }
        .foregroundColor(.white)
        .padding(24)
        .frame(width: 340, alignment: .leading)
        .background(
            LinearGradient(colors: [Color(red: 0.98, green: 0.28, blue: 0.45), Color(red: 0.45, green: 0.2, blue: 0.95)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    private func formatted(_ minutes: Double) -> String {
        let total = Int(minutes.rounded())
        if total >= 60 { return "\(total / 60) h \(String(format: "%02d", total % 60))" }
        return "\(total) min"
    }
}

struct RecapView: View {
    @EnvironmentObject var library: LibraryStore
    @Environment(\.dismiss) private var dismiss
    @State private var days = 7
    @State private var image: UIImage?

    private var data: RecapData {
        let minutes = library.listeningMinutes(days: days).reduce(0) { $0 + $1.minutes }
        let top = Array(library.mostPlayed.prefix(3))
        var perArtist: [String: Int] = [:]
        for song in library.songs {
            if let count = library.playCounts[song.id], count > 0 { perArtist[song.displayArtist, default: 0] += count }
        }
        return RecapData(
            title: days == 7 ? L("Cette semaine") : L("30 derniers jours"),
            minutes: minutes,
            plays: library.playCounts.values.reduce(0, +),
            streak: library.listeningStreak,
            topArtist: perArtist.max { $0.value < $1.value }?.key,
            topSongs: top.map { ($0.title, $0.displayArtist) }
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    Picker("", selection: $days) {
                        Text(L("7 jours")).tag(7)
                        Text(L("30 jours")).tag(30)
                    }
                    .pickerStyle(.segmented)
                    RecapCard(data: data)
                        .shadow(color: .black.opacity(0.25), radius: 16, y: 8)
                    if let image = image {
                        ShareLink(item: Image(uiImage: image),
                                  preview: SharePreview(L("Mon récap Music"), image: Image(uiImage: image))) {
                            Label(L("Partager mon récap"), systemImage: "square.and.arrow.up")
                                .font(.system(size: 16, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding()
            }
            .navigationTitle(L("Mon récap"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Fermer")) { dismiss() } }
            }
            .onAppear { render() }
            .onChange(of: days) { _ in render() }
        }
    }

    /// Transforme la carte en image à partager.
    private func render() {
        let renderer = ImageRenderer(content: RecapCard(data: data))
        renderer.scale = 3
        image = renderer.uiImage
    }
}
