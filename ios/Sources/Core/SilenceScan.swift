import AVFoundation

/// Transitions façon DJ : repère le silence à la fin d'un morceau et au début du suivant,
/// pour que le fondu enchaîné commence quand la musique s'arrête vraiment (et pas pendant
/// 8 secondes de silence) et que le morceau suivant démarre directement sur la musique.
enum SilenceScan {
    /// Seuil de silence (amplitude moyenne, environ −45 dB).
    private static let threshold: Float = 0.0056

    /// Moment (s) où la musique se termine, en ignorant le silence final ; nil si rien à couper.
    static func musicEnd(of url: URL) -> Double? {
        guard let file = try? AVAudioFile(forReading: url) else { return nil }
        let rate = file.processingFormat.sampleRate
        let total = file.length
        let span = AVAudioFramePosition(min(Double(total), rate * 20))
        guard span > 0, let levels = levels(file, from: total - span, count: span) else { return nil }
        guard let last = levels.lastIndex(where: { $0 > threshold }) else { return nil }
        let end = Double(total - span) / rate + Double(last + 1) * window
        let duration = Double(total) / rate
        // Moins d'une seconde de silence : rien à gagner.
        return duration - end > 1 ? end : nil
    }

    /// Image (frame) où la musique commence, en sautant le silence du début (au plus 8 s).
    static func musicStart(of file: AVAudioFile) -> AVAudioFramePosition {
        let rate = file.processingFormat.sampleRate
        let span = AVAudioFramePosition(min(Double(file.length), rate * 8))
        guard span > 0, let levels = levels(file, from: 0, count: span),
              let first = levels.firstIndex(where: { $0 > threshold }) else { return 0 }
        let seconds = max(0, Double(first) * window - 0.05)
        return AVAudioFramePosition(seconds * rate)
    }

    private static let window = 0.05

    /// Niveau moyen par tranche de 50 ms.
    private static func levels(_ file: AVAudioFile, from start: AVAudioFramePosition, count: AVAudioFramePosition) -> [Float]? {
        let format = file.processingFormat
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)) else { return nil }
        let previous = file.framePosition
        defer { file.framePosition = previous }
        file.framePosition = max(0, start)
        do { try file.read(into: buffer, frameCount: AVAudioFrameCount(count)) } catch { return nil }
        guard let channels = buffer.floatChannelData else { return nil }
        let frames = Int(buffer.frameLength)
        let step = max(1, Int(format.sampleRate * window))
        var out: [Float] = []
        out.reserveCapacity(frames / step + 1)
        var index = 0
        while index < frames {
            let end = min(frames, index + step)
            var sum: Float = 0
            for frame in index..<end { sum += abs(channels[0][frame]) }
            out.append(sum / Float(end - index))
            index = end
        }
        return out
    }
}
