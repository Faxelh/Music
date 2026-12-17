import AVFoundation
import SwiftUI

/// Fabrique une sonnerie : un extrait de moins de 30 s en M4A, que l'iPhone (iOS 26 et plus)
/// propose ensuite avec « Utiliser comme sonnerie » dans le menu Partager.
final class RingtoneExporter: ObservableObject {
    @Published private(set) var working = false
    @Published private(set) var result: URL?
    @Published private(set) var failed: String?

    /// Dossier temporaire : la sonnerie n'apparaît pas comme un morceau de plus dans la bibliothèque.
    static var folder: URL {
        let base = FileManager.default.temporaryDirectory
        let url = base.appendingPathComponent("Sonneries", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func export(asset url: URL, title: String, start: Double, length: Double) {
        guard !working else { return }
        working = true
        result = nil
        failed = nil
        let asset = AVURLAsset(url: url)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            working = false
            failed = L("Impossible de créer la sonnerie pour ce fichier.")
            return
        }
        let safe = title.components(separatedBy: CharacterSet(charactersIn: "/\\:*?\"<>|")).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        var target = Self.folder.appendingPathComponent(String((safe.isEmpty ? L("Sonnerie") : safe).prefix(60)) + ".m4a")
        var n = 2
        while FileManager.default.fileExists(atPath: target.path) {
            target = Self.folder.appendingPathComponent(String((safe.isEmpty ? L("Sonnerie") : safe).prefix(60)) + " \(n).m4a")
            n += 1
        }
        session.outputURL = target
        session.outputFileType = .m4a
        session.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600),
                                        duration: CMTime(seconds: length, preferredTimescale: 600))
        // Fondu d'entrée et de sortie : la sonnerie ne commence ni ne s'arrête d'un coup.
        if let track = asset.tracks(withMediaType: .audio).first {
            let parameters = AVMutableAudioMixInputParameters(track: track)
            let begin = CMTime(seconds: start, preferredTimescale: 600)
            let fade = CMTime(seconds: min(1.5, length / 6), preferredTimescale: 600)
            let end = CMTime(seconds: start + length, preferredTimescale: 600)
            parameters.setVolumeRamp(fromStartVolume: 0, toEndVolume: 1, timeRange: CMTimeRange(start: begin, duration: fade))
            parameters.setVolumeRamp(fromStartVolume: 1, toEndVolume: 0, timeRange: CMTimeRange(start: CMTimeSubtract(end, fade), duration: fade))
            let mix = AVMutableAudioMix()
            mix.inputParameters = [parameters]
            session.audioMix = mix
        }
        session.exportAsynchronously { [weak self] in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.working = false
                if session.status == .completed {
                    self.result = target
                } else {
                    try? FileManager.default.removeItem(at: target)
                    self.failed = session.error?.localizedDescription ?? L("Impossible de créer la sonnerie pour ce fichier.")
                }
            }
        }
    }
}

/// Écran « Définir comme sonnerie » : choisir l'extrait, l'écouter, créer, puis Partager › Utiliser comme sonnerie.
struct RingtoneMakerView: View {
    let title: String
    let duration: Double
    /// Rend l'adresse du fichier audio (après préparation éventuelle, ex. musique de l'iPhone).
    let prepare: (@escaping (URL?) -> Void) -> Void

    @Environment(\.dismiss) private var dismiss
    @StateObject private var exporter = RingtoneExporter()
    @State private var source: URL?
    @State private var preparing = true
    @State private var start: Double = 0
    @State private var length: Double = 29
    @State private var preview: AVAudioPlayer?
    @State private var stopTask: DispatchWorkItem?

    private var total: Double { max(duration, 1) }
    private var maxStart: Double { max(0, total - length) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(title).font(.ui(size: 16, weight: .semibold))
                    Picker(L("Durée"), selection: $length) {
                        Text("15 s").tag(15.0)
                        Text("20 s").tag(20.0)
                        Text("29 s").tag(29.0)
                    }
                    .pickerStyle(.segmented)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L("De {start} à {end}", ["start": Fmt.clock(start), "end": Fmt.clock(min(total, start + length))]))
                            .font(.ui(size: 14))
                        if maxStart > 0 {
                            Slider(value: $start, in: 0...maxStart)
                        }
                    }
                    Button {
                        togglePreview()
                    } label: {
                        Label(preview == nil ? L("Écouter l'extrait") : L("Arrêter"), systemImage: preview == nil ? "play.circle" : "stop.circle")
                    }
                    .disabled(source == nil)
                } header: {
                    Text(L("Extrait"))
                } footer: {
                    Text(L("Une sonnerie d'iPhone dure moins de 30 secondes. Un fondu est ajouté au début et à la fin."))
                }

                Section {
                    if preparing {
                        ProgressView()
                    } else if source == nil {
                        Label(L("Impossible de créer la sonnerie pour ce fichier."), systemImage: "exclamationmark.triangle")
                            .foregroundColor(.orange)
                    } else if exporter.working {
                        HStack { ProgressView(); Text(L("Création de la sonnerie…")) }
                    } else if let result = exporter.result {
                        Label(L("Sonnerie prête : {name}", ["name": result.lastPathComponent]), systemImage: "checkmark.circle.fill")
                            .foregroundColor(.green)
                        ShareLink(item: result) {
                            Label(L("Partager › Utiliser comme sonnerie"), systemImage: "bell.badge")
                        }
                    } else {
                        if let failed = exporter.failed {
                            Label(failed, systemImage: "exclamationmark.triangle").foregroundColor(.orange)
                        }
                        Button {
                            stopPreview()
                            if let source = source {
                                exporter.export(asset: source, title: title, start: start, length: min(length, total))
                            }
                        } label: {
                            Label(L("Créer la sonnerie"), systemImage: "bell.and.waves.left.and.right")
                        }
                        .disabled(source == nil)
                    }
                } footer: {
                    Text(L("Puis touchez « Partager », « Plus », puis « Utiliser comme sonnerie » (iOS 26 et plus). Avant iOS 26, enregistrez-la dans Fichiers puis importez-la avec GarageBand."))
                }
            }
            .navigationTitle(L("Définir comme sonnerie"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Fermer")) { dismiss() }
                }
            }
        }
        .onAppear {
            // Par défaut vers le premier tiers : souvent le refrain, rarement le silence du début.
            if total > 90 { start = min(maxStart, total * 0.3) }
            prepare { url in
                DispatchQueue.main.async {
                    source = url
                    preparing = false
                }
            }
        }
        .onChange(of: length) { _ in
            start = min(start, maxStart)
            stopPreview()
        }
        .onDisappear { stopPreview() }
    }

    private func togglePreview() {
        if preview != nil { stopPreview(); return }
        guard let source = source, let player = try? AVAudioPlayer(contentsOf: source) else { return }
        player.currentTime = start
        player.play()
        preview = player
        let task = DispatchWorkItem { stopPreview() }
        stopTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + min(length, total), execute: task)
    }

    private func stopPreview() {
        stopTask?.cancel()
        stopTask = nil
        preview?.stop()
        preview = nil
    }
}
