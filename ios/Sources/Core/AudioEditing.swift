import AVFoundation
import Foundation

/// Montage audio non destructif : le fichier d'origine n'est jamais modifié.
enum AudioEditing {
    /// Garde l'extrait [start, end] ou retire cette portion (les deux parties restantes sont réunies).
    /// Le résultat est un fichier M4A.
    static func edit(source: URL, target: URL, start: Double, end: Double, removeSelection: Bool,
                     progress: ((Double) -> Void)? = nil,
                     exportSession: ((AVAssetExportSession) -> Void)? = nil,
                     completion: @escaping (Result<Void, Error>) -> Void) {
        func fail(_ code: Int, _ text: String) {
            completion(.failure(NSError(domain: "MusicAudioEdit", code: code,
                                        userInfo: [NSLocalizedDescriptionKey: text])))
        }
        let asset = AVURLAsset(url: source)
        guard let sourceTrack = asset.tracks(withMediaType: .audio).first else {
            fail(1, L("Aucune piste audio utilisable dans ce fichier."))
            return
        }
        let total = asset.duration.seconds
        guard total.isFinite, total > 0, start.isFinite, end.isFinite,
              start >= 0, end <= total + 0.05, end - start >= 0.25,
              (!removeSelection || total - (end - start) >= 0.25) else {
            fail(2, L("La plage audio sélectionnée n'est pas valide."))
            return
        }
        let composition = AVMutableComposition()
        guard let outputTrack = composition.addMutableTrack(withMediaType: .audio,
                                                             preferredTrackID: kCMPersistentTrackID_Invalid) else {
            fail(3, L("Music n'a pas pu préparer le montage audio."))
            return
        }
        let scale = max(asset.duration.timescale, 600)
        let startTime = CMTime(seconds: start, preferredTimescale: scale)
        let endTime = CMTime(seconds: min(end, total), preferredTimescale: scale)
        do {
            if removeSelection {
                if startTime > .zero {
                    try outputTrack.insertTimeRange(CMTimeRange(start: .zero, duration: startTime), of: sourceTrack, at: .zero)
                }
                let tail = asset.duration - endTime
                if tail > .zero {
                    try outputTrack.insertTimeRange(CMTimeRange(start: endTime, duration: tail), of: sourceTrack, at: startTime)
                }
            } else {
                try outputTrack.insertTimeRange(CMTimeRange(start: startTime, duration: endTime - startTime),
                                                of: sourceTrack, at: .zero)
            }
        } catch {
            completion(.failure(error))
            return
        }
        guard let export = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetAppleM4A),
              export.supportedFileTypes.contains(.m4a) else {
            fail(4, L("L'export audio M4A n'est pas disponible sur cet appareil."))
            return
        }
        export.outputURL = target
        export.outputFileType = .m4a
        export.shouldOptimizeForNetworkUse = true
        exportSession?(export)
        let timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { _ in
            DispatchQueue.main.async { progress?(Double(export.progress)) }
        }
        export.exportAsynchronously {
            DispatchQueue.main.async {
                timer.invalidate()
                if export.status == .completed {
                    progress?(1)
                    completion(.success(()))
                } else {
                    try? FileManager.default.removeItem(at: target)
                    completion(.failure(export.error ?? NSError(domain: "MusicAudioEdit", code: 5,
                        userInfo: [NSLocalizedDescriptionKey: L("La modification audio a échoué.")])))
                }
            }
        }
    }

    /// Hauteur du son tous les `1/count` de la durée (pour dessiner la forme d'onde).
    static func peaks(of url: URL, count: Int) -> [Float] {
        let asset = AVURLAsset(url: url)
        let seconds = asset.duration.seconds
        guard seconds.isFinite, seconds > 0, count > 0,
              let track = asset.tracks(withMediaType: .audio).first,
              let reader = try? AVAssetReader(asset: asset) else { return [] }
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
            AVNumberOfChannelsKey: 1,
            AVSampleRateKey: 8000,
        ]
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
        guard reader.canAdd(output) else { return [] }
        reader.add(output)
        guard reader.startReading() else { return [] }
        let perBucket = max(1, Int(seconds * 8000) / count)
        var peaks = [Float](repeating: 0, count: count)
        var index = 0
        while let buffer = output.copyNextSampleBuffer() {
            guard let block = CMSampleBufferGetDataBuffer(buffer) else { continue }
            let length = CMBlockBufferGetDataLength(block)
            let usable = length - length % 2
            guard usable > 0 else { continue }
            var samples = [Int16](repeating: 0, count: usable / 2)
            let copied: OSStatus = samples.withUnsafeMutableBytes { raw in
                guard let base = raw.baseAddress else { return -1 }
                return CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: usable, destination: base)
            }
            guard copied == kCMBlockBufferNoErr else { continue }
            for value in samples {
                let bucket = min(count - 1, index / perBucket)
                let amplitude = abs(Float(value)) / 32768
                if amplitude > peaks[bucket] { peaks[bucket] = amplitude }
                index += 1
            }
        }
        let loudest = peaks.max() ?? 0
        guard loudest > 0 else { return peaks }
        return peaks.map { min(1, $0 / loudest) }
    }
}
