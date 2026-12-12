import AVFoundation
import SwiftUI

/// Mode voiture : écran sombre, textes et boutons très grands, gestes simples.
/// Glisser à gauche ou à droite change de morceau, toucher le centre met en pause.
/// Le titre peut être annoncé à voix haute à chaque changement.
struct CarModeView: View {
    @EnvironmentObject var player: AudioEngine
    @Environment(\.dismiss) private var dismiss
    @AppStorage("carAnnounce") private var announce = true
    @State private var drag: CGFloat = 0
    @State private var voice = AVSpeechSynthesizer()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 24) {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 60, height: 60)
                            .background(Circle().fill(Color.white.opacity(0.12)))
                    }
                    Spacer()
                    Button {
                        announce.toggle()
                    } label: {
                        Image(systemName: announce ? "speaker.wave.2.fill" : "speaker.slash.fill")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(announce ? .green : .white)
                            .frame(width: 60, height: 60)
                            .background(Circle().fill(Color.white.opacity(0.12)))
                    }
                }
                Spacer()
                if let song = player.current {
                    SongArtwork(song: song, size: 150, radius: 20)
                    Text(song.title)
                        .font(.system(size: 34, weight: .heavy))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .minimumScaleFactor(0.6)
                    Text(song.displayArtist)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(.white.opacity(0.65))
                        .lineLimit(1)
                }
                Spacer()
                HStack(spacing: 18) {
                    bigButton("backward.fill", size: 34) { change(forward: false) }
                    bigButton(player.isPlaying ? "pause.fill" : "play.fill", size: 48, main: true) { player.toggle() }
                    bigButton("forward.fill", size: 34) { change(forward: true) }
                }
                Text(L("Glissez pour changer de morceau, touchez pour mettre en pause."))
                    .font(.system(size: 14))
                    .foregroundColor(.white.opacity(0.45))
                    .multilineTextAlignment(.center)
            }
            .padding(24)
            .offset(x: drag * 0.3)
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 30)
                .onChanged { drag = $0.translation.width }
                .onEnded { value in
                    withAnimation(.spring()) { drag = 0 }
                    if value.translation.width < -80 { change(forward: true) }
                    else if value.translation.width > 80 { change(forward: false) }
                }
        )
        .onTapGesture { player.toggle() }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            voice.stopSpeaking(at: .immediate)
        }
        .statusBarHidden()
    }

    private func bigButton(_ icon: String, size: CGFloat, main: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size, weight: .bold))
                .foregroundColor(main ? .black : .white)
                .frame(width: main ? 120 : 96, height: main ? 120 : 96)
                .background(Circle().fill(main ? Color.white : Color.white.opacity(0.14)))
        }
        .buttonStyle(.plain)
    }

    private func change(forward: Bool) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        if forward { player.next() } else { player.previous() }
        guard announce else { return }
        // Petit délai : le morceau suivant est chargé avant d'annoncer son titre.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            guard let song = player.current else { return }
            voice.stopSpeaking(at: .immediate)
            let line = AVSpeechUtterance(string: song.title + ", " + song.displayArtist)
            line.volume = 0.9
            voice.speak(line)
        }
    }
}
