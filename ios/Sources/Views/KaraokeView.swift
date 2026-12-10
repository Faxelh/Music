import SwiftUI

/// Mode karaoké : la voix du morceau est baissée et les paroles s'affichent en grand,
/// ligne par ligne, au rythme de la musique.
struct KaraokeView: View {
    @EnvironmentObject var player: AudioEngine
    @EnvironmentObject var library: LibraryStore
    @ObservedObject private var store = LyricsStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var depth: Double = 1
    @State private var pitch: Double = 0
    @State private var wasKaraoke = false

    private var lines: [LyricLine] { store.lyrics?.lines ?? [] }
    private var synced: Bool { store.lyrics?.isSynced ?? false }
    private var currentLine: Int? { store.lyrics?.currentIndex(at: player.currentTime) }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.08, green: 0.04, blue: 0.18), Color.black],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 0) {
                header
                lyricsArea
                controls
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            wasKaraoke = player.karaoke
            depth = Double(player.karaokeDepth)
            pitch = Double(player.semitones)
            player.setKaraoke(true)
            if let song = player.current { store.load(song, autoSearch: false) }
        }
        .onDisappear {
            // On ne laisse pas la voix baissée après avoir quitté le karaoké.
            if !wasKaraoke { player.setKaraoke(false) }
        }
        .onChange(of: player.current) { song in
            if let song = song { store.load(song, autoSearch: false) }
        }
    }

    private var header: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 44, height: 44)
            }
            Spacer()
            VStack(spacing: 2) {
                Text(L("Karaoké"))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white.opacity(0.7))
                Text(player.current?.title ?? "")
                    .font(.system(size: 16, weight: .semibold))
                    .lineLimit(1)
            }
            Spacer()
            Color.clear.frame(width: 44, height: 44)
        }
        .foregroundColor(.white)
        .padding(.horizontal, 8)
    }

    private var lyricsArea: some View {
        Group {
            if lines.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "quote.bubble")
                        .font(.system(size: 44))
                        .foregroundColor(.white.opacity(0.5))
                    Text(L("Pas de paroles pour ce morceau."))
                        .foregroundColor(.white.opacity(0.75))
                    Text(L("Ajoutez-les depuis l'écran Paroles, puis revenez ici."))
                        .font(.system(size: 13))
                        .foregroundColor(.white.opacity(0.5))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 30)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 18) {
                            Color.clear.frame(height: 40)
                            ForEach(Array(lines.enumerated()), id: \.element.id) { offset, line in
                                let active = synced && offset == currentLine
                                Text(line.text.isEmpty ? " " : line.text)
                                    .font(.system(size: active ? 30 : 22, weight: active ? .heavy : .semibold))
                                    .foregroundColor(active ? .white : .white.opacity(0.42))
                                    .multilineTextAlignment(.center)
                                    .frame(maxWidth: .infinity)
                                    .id(offset)
                                    .onTapGesture {
                                        if let time = line.time { player.seek(to: time) }
                                    }
                            }
                            Color.clear.frame(height: 60)
                        }
                        .padding(.horizontal, 22)
                        .animation(.easeInOut(duration: 0.25), value: currentLine)
                    }
                    .onChange(of: currentLine) { value in
                        guard synced, let value = value else { return }
                        withAnimation(.easeInOut(duration: 0.4)) {
                            proxy.scrollTo(value, anchor: .center)
                        }
                    }
                }
            }
        }
    }

    private var controls: some View {
        VStack(spacing: 14) {
            if !synced && !lines.isEmpty {
                Text(L("Paroles non synchronisées : elles ne défilent pas toutes seules."))
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.6))
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Label(L("Voix d'origine"), systemImage: "waveform")
                        .font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Text(depth > 0.85 ? L("Très atténuée") : (depth > 0.4 ? L("Atténuée") : L("Presque normale")))
                        .font(.system(size: 13))
                        .foregroundColor(.white.opacity(0.7))
                }
                Slider(value: $depth, in: 0...1)
                    .onChange(of: depth) { value in player.setKaraokeDepth(Float(value)) }
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Label(L("Ma tonalité"), systemImage: "tuningfork")
                        .font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Text(pitch == 0 ? L("Normale") : String(format: "%+.0f", pitch))
                        .font(.system(size: 13, weight: .semibold).monospacedDigit())
                        .foregroundColor(.white.opacity(0.7))
                }
                Slider(value: $pitch, in: -6...6, step: 1)
                    .onChange(of: pitch) { value in player.setPitch(semitones: Float(value)) }
            }
            HStack(spacing: 34) {
                Button { player.previous() } label: {
                    Image(systemName: "backward.fill").font(.system(size: 24))
                }
                Button { player.toggle() } label: {
                    Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 58))
                }
                Button { player.next() } label: {
                    Image(systemName: "forward.fill").font(.system(size: 24))
                }
            }
            .foregroundColor(.white)
            Text(L("Le karaoké baisse les fréquences de la voix. Selon l'enregistrement, il peut en rester un peu."))
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.45))
                .multilineTextAlignment(.center)
        }
        .foregroundColor(.white)
        .padding(.horizontal, 22)
        .padding(.bottom, 18)
    }
}
