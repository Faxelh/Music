import AVFoundation
import SwiftUI

/// Forme d'onde avec deux poignées : début et fin de la partie à garder (ou à retirer).
struct WaveformRangeView: View {
    let peaks: [Float]
    let duration: Double
    @Binding var start: Double
    @Binding var end: Double
    let removing: Bool

    var body: some View {
        GeometryReader { geometry in
            let width = max(geometry.size.width, 1)
            let height = geometry.size.height
            let total = max(duration, 0.1)
            let startX = width * CGFloat(start / total)
            let endX = width * CGFloat(end / total)
            ZStack(alignment: .leading) {
                Canvas { context, size in
                    guard !peaks.isEmpty else { return }
                    let barWidth = size.width / CGFloat(peaks.count)
                    for (index, peak) in peaks.enumerated() {
                        let barHeight = max(3, CGFloat(peak) * size.height)
                        let rect = CGRect(x: CGFloat(index) * barWidth + 0.5, y: (size.height - barHeight) / 2,
                                          width: max(1, barWidth - 1), height: barHeight)
                        let time = (Double(index) + 0.5) / Double(peaks.count) * total
                        let inside = time >= start && time <= end
                        let kept = removing ? !inside : inside
                        let color: Color = kept ? Color.pink : Color.gray.opacity(0.45)
                        context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(color))
                    }
                }
                handle(height: height)
                    .offset(x: startX - 15)
                    .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("wave")).onChanged { value in
                        let time = Double(min(max(value.location.x, 0), width) / width) * total
                        start = min(max(0, time), end - 0.25)
                    })
                handle(height: height)
                    .offset(x: endX - 15)
                    .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("wave")).onChanged { value in
                        let time = Double(min(max(value.location.x, 0), width) / width) * total
                        end = max(min(total, time), start + 0.25)
                    })
            }
            .coordinateSpace(name: "wave")
        }
        .frame(height: 110)
    }

    private func handle(height: CGFloat) -> some View {
        ZStack {
            Color.clear.frame(width: 30, height: height)
            Capsule().fill(Color.white).frame(width: 4, height: height)
                .shadow(color: .black.opacity(0.4), radius: 2)
        }
        .contentShape(Rectangle())
    }
}

/// Couper un morceau : garder un extrait ou retirer une partie. L'original reste intact.
struct AudioEditorView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var player: AudioEngine
    @Environment(\.dismiss) private var dismiss
    let song: Song

    @State private var duration = 1.0
    @State private var start = 0.0
    @State private var end = 1.0
    @State private var operation = "extract"
    @State private var peaks: [Float] = []
    @State private var exporting = false
    @State private var progress = 0.0
    @State private var error: String?
    @State private var currentExport: AVAssetExportSession?
    @State private var preview: AVPlayer?
    @State private var previewing = false
    @State private var observer: NSObjectProtocol?

    private var resultLength: Double {
        operation == "extract" ? end - start : duration - (end - start)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(song.title).font(.ui(.headline))
                    Text(L("L'original reste intact. Le résultat est un nouveau fichier M4A."))
                        .font(.ui(.footnote)).foregroundStyle(.secondary)
                }
                Section(L("Montage")) {
                    Picker(L("Montage"), selection: $operation) {
                        Text(L("Garder l'extrait")).tag("extract")
                        Text(L("Supprimer cette partie")).tag("remove")
                    }
                    .pickerStyle(.segmented)
                    WaveformRangeView(peaks: peaks, duration: duration, start: $start, end: $end,
                                      removing: operation == "remove")
                        .padding(.vertical, 6)
                    HStack {
                        Text(L("Début : {time}", ["time": clock(start)]))
                        Spacer()
                        Text(L("Fin : {time}", ["time": clock(end)]))
                    }
                    .font(.system(size: 14, weight: .medium).monospacedDigit())
                    Stepper(value: $start, in: 0...max(0.1, end - 0.25), step: 0.1) {
                        Text(L("Début"))
                    }
                    Stepper(value: $end, in: min(duration, start + 0.25)...max(duration, start + 0.25), step: 0.1) {
                        Text(L("Fin"))
                    }
                    Text(L("Durée du résultat : {time}", ["time": clock(max(0, resultLength))]))
                        .font(.ui(.footnote)).foregroundStyle(.secondary)
                }
                Section {
                    Button { togglePreview() } label: {
                        Label(previewing ? L("Arrêter l'écoute") : L("Écouter la sélection"),
                              systemImage: previewing ? "stop.fill" : "play.fill")
                    }
                    if exporting {
                        ProgressView(value: progress)
                        Button(L("Annuler"), role: .destructive) { currentExport?.cancelExport() }
                    } else {
                        Button { exportEdit() } label: {
                            Label(operation == "extract" ? L("Créer l'extrait") : L("Retirer cette partie"),
                                  systemImage: "scissors")
                        }
                        .disabled(resultLength < 0.25)
                    }
                    if let error { Text(error).foregroundStyle(.red).font(.ui(.footnote)) }
                }
            }
            .navigationTitle(L("Couper l'audio"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(exporting ? L("Annuler") : L("Fermer")) {
                        if exporting { currentExport?.cancelExport() } else { dismiss() }
                    }
                }
            }
            .interactiveDismissDisabled(exporting)
        }
        .onAppear {
            let value = AVURLAsset(url: song.url).duration.seconds
            duration = value.isFinite ? max(value, 1) : max(song.duration, 1)
            end = duration
            let url = song.url
            DispatchQueue.global(qos: .userInitiated).async {
                let found = AudioEditing.peaks(of: url, count: 120)
                DispatchQueue.main.async { peaks = found }
            }
        }
        .onDisappear { stopPreview() }
    }

    private func clock(_ seconds: Double) -> String {
        let total = max(0, seconds)
        let minutes = Int(total) / 60
        let rest = total - Double(minutes * 60)
        return String(format: "%d:%04.1f", minutes, rest)
    }

    // MARK: - Écoute de la sélection

    private func togglePreview() {
        if previewing { stopPreview(); return }
        player.pause()
        let item = AVPlayerItem(url: song.url)
        let (from, to): (Double, Double) = operation == "extract" ? (start, end) : (max(0, start - 3), start)
        item.forwardPlaybackEndTime = CMTime(seconds: to, preferredTimescale: 600)
        let avPlayer = AVPlayer(playerItem: item)
        observer = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item,
                                                          queue: .main) { _ in stopPreview() }
        preview = avPlayer
        previewing = true
        avPlayer.seek(to: CMTime(seconds: from, preferredTimescale: 600), toleranceBefore: .zero,
                      toleranceAfter: .zero) { _ in avPlayer.play() }
    }

    private func stopPreview() {
        preview?.pause()
        preview = nil
        previewing = false
        if let observer = observer {
            NotificationCenter.default.removeObserver(observer)
            self.observer = nil
        }
    }

    // MARK: - Export

    private func exportEdit() {
        stopPreview()
        let source = song.url
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        // Le résultat va à côté du fichier d'origine; sinon (musique de l'iPhone, dossier lié) dans Music.
        let folder = song.source == "doc" ? source.deletingLastPathComponent() : documents
        let name = song.title.replacingOccurrences(of: "/", with: "-")
            + (operation == "extract" ? " (extrait)" : " (modifié)")
        var target = folder.appendingPathComponent(name).appendingPathExtension("m4a")
        var suffix = 2
        while FileManager.default.fileExists(atPath: target.path) {
            target = folder.appendingPathComponent("\(name) \(suffix)").appendingPathExtension("m4a")
            suffix += 1
        }
        exporting = true
        error = nil
        progress = 0
        AudioEditing.edit(source: source, target: target, start: start, end: end,
                          removeSelection: operation == "remove", progress: { progress = $0 },
                          exportSession: { currentExport = $0 }) { result in
            exporting = false
            currentExport = nil
            switch result {
            case .success:
                library.scan(force: true) { _ in
                    AppState.shared.show(L("Audio créé : {name}", ["name": target.lastPathComponent]), .ok)
                    dismiss()
                }
            case .failure(let failure):
                error = failure.localizedDescription
            }
        }
    }
}
