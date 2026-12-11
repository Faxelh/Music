import AVFoundation
import Combine
import Foundation

/// Ce que Music mesure dans un morceau, sur l'iPhone, sans rien envoyer sur Internet.
struct AudioTraits: Codable, Equatable {
    /// Battements par minute (0 si introuvable).
    var bpm: Double
    /// Énergie perçue, 0 (très calme) à 1 (très fort).
    var energy: Double
    /// Brillance : 0 (sourd, grave) à 1 (brillant, aigu).
    var brightness: Double
    /// Volume moyen du morceau en décibels (négatif), pour égaliser le niveau entre les titres.
    var loudness: Double?
    /// Date de l'analyse (pour refaire si le fichier change).
    var modified: Double
}

/// Une ambiance : un ensemble de morceaux dont les mesures se ressemblent.
struct Mood: Identifiable {
    let id: String
    let name: String
    let subtitle: String
    let icon: String
    let colors: [String]

    /// Note de 0 à 1 : à quel point ce morceau correspond à l'ambiance.
    func score(_ traits: AudioTraits) -> Double {
        let bpm = traits.bpm > 0 ? traits.bpm : 100
        let energy = traits.energy
        let bright = traits.brightness
        func near(_ value: Double, _ target: Double, _ width: Double) -> Double {
            max(0, 1 - abs(value - target) / width)
        }
        switch id {
        case "calm":
            return 0.5 * (1 - energy) + 0.3 * near(bpm, 72, 55) + 0.2 * (1 - bright)
        case "focus":
            return 0.4 * near(energy, 0.35, 0.4) + 0.35 * near(bpm, 95, 45) + 0.25 * (1 - bright)
        case "sport":
            return 0.45 * energy + 0.4 * near(bpm, 150, 45) + 0.15 * bright
        case "party":
            return 0.4 * energy + 0.35 * near(bpm, 122, 28) + 0.25 * bright
        case "night":
            return 0.45 * (1 - bright) + 0.35 * (1 - energy) + 0.2 * near(bpm, 85, 45)
        default:
            return 0
        }
    }

    static var all: [Mood] {
        [
            Mood(id: "calm", name: L("Calme"), subtitle: L("Doux et posé"), icon: "leaf.fill",
                 colors: ["26B38C", "1A6699"]),
            Mood(id: "focus", name: L("Concentration"), subtitle: L("Pour travailler sans être distrait"), icon: "brain.head.profile",
                 colors: ["4D6BD9", "2A2E8C"]),
            Mood(id: "sport", name: L("Sport"), subtitle: L("Rythme rapide, énergie haute"), icon: "figure.run",
                 colors: ["FF7319", "E62633"]),
            Mood(id: "party", name: L("Fête"), subtitle: L("Ça donne envie de danser"), icon: "party.popper.fill",
                 colors: ["F2338C", "8033F2"]),
            Mood(id: "night", name: L("Nuit"), subtitle: L("Sourd et enveloppant"), icon: "moon.stars.fill",
                 colors: ["3D4480", "16182E"]),
        ]
    }
}

/// Analyse les morceaux sur l'iPhone : tempo, énergie, brillance.
/// Tout est gardé dans un fichier de l'app, rien ne sort du téléphone.
final class AudioAnalysis: ObservableObject {
    static let shared = AudioAnalysis()

    @Published private(set) var traits: [String: AudioTraits] = [:]
    @Published private(set) var running = false
    @Published private(set) var progress: Double = 0
    @Published private(set) var remaining = 0

    private var cancelled = false
    private let queue = DispatchQueue(label: "music.analysis", qos: .utility)

    private static var fileURL: URL {
        LibraryStore.documents.appendingPathComponent(".music-traits.json")
    }

    init() {
        if let data = try? Data(contentsOf: AudioAnalysis.fileURL),
           let saved = try? JSONDecoder().decode([String: AudioTraits].self, from: data) {
            traits = saved
        }
    }

    func measured(for song: Song) -> AudioTraits? {
        guard let found = traits[song.id] else { return nil }
        // Le fichier a changé depuis l'analyse : la mesure ne vaut plus rien.
        if song.modified > 0, abs(found.modified - song.modified) > 1 { return nil }
        return found
    }

    /// Morceaux pas encore mesurés (ou dont le fichier a changé).
    func pending(in songs: [Song]) -> [Song] {
        songs.filter { measured(for: $0) == nil && FileManager.default.fileExists(atPath: $0.url.path) }
    }

    func analyzeAll(_ songs: [Song]) {
        guard !running else { return }
        let todo = pending(in: songs)
        guard !todo.isEmpty else { return }
        running = true
        cancelled = false
        progress = 0
        remaining = todo.count
        queue.async { [weak self] in
            guard let self = self else { return }
            var done = 0
            var batch: [String: AudioTraits] = [:]
            for song in todo {
                if self.cancelled { break }
                if let measured = AudioAnalysis.measure(song) {
                    batch[song.id] = measured
                }
                done += 1
                if batch.count >= 12 || done == todo.count {
                    let chunk = batch
                    batch = [:]
                    DispatchQueue.main.async {
                        self.traits.merge(chunk) { _, new in new }
                        self.save()
                    }
                }
                let value = Double(done) / Double(todo.count)
                let left = todo.count - done
                DispatchQueue.main.async {
                    self.progress = value
                    self.remaining = left
                }
            }
            DispatchQueue.main.async {
                self.running = false
                self.remaining = 0
                self.save()
            }
        }
    }

    func cancel() {
        cancelled = true
    }

    /// Remet en place les mesures d'une sauvegarde.
    func restore(_ saved: [String: AudioTraits], merge: Bool) {
        if merge {
            traits.merge(saved) { current, _ in current }
        } else {
            traits = saved
        }
        save()
    }

    func forget() {
        traits = [:]
        try? FileManager.default.removeItem(at: AudioAnalysis.fileURL)
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(traits) else { return }
        try? data.write(to: AudioAnalysis.fileURL, options: .atomic)
    }

    // MARK: - Mesure

    /// Lit un extrait du morceau et en tire le tempo, l'énergie et la brillance.
    /// On ne lit pas tout le fichier : 60 secondes prises après le début suffisent et vont vite.
    /// L'ambiance qui va avec l'heure qu'il est : calme au réveil, concentration le matin,
    /// énergie l'après-midi, fête le soir, nuit tard. Sert au bouton « Pour maintenant ».
    static func moodForNow(_ date: Date = Date()) -> Mood {
        let hour = Calendar.current.component(.hour, from: date)
        let id: String
        switch hour {
        case 0..<6: id = "night"
        case 6..<9: id = "calm"
        case 9..<13: id = "focus"
        case 13..<17: id = "sport"
        case 17..<22: id = "party"
        default: id = "night"
        }
        return Mood.all.first { $0.id == id } ?? Mood.all[0]
    }

    /// « Pour maintenant » : l'ambiance de l'heure, mêlée de vos titres les plus écoutés,
    /// pour que ça vous ressemble au lieu d'être une simple sélection par mesures.
    func rightNow(from songs: [Song], favourites: Set<String>, plays: [String: Int], limit: Int = 30) -> [Song] {
        let mood = AudioAnalysis.moodForNow()
        let maxPlays = Double(plays.values.max() ?? 1)
        let scored = songs.compactMap { song -> (Song, Double)? in
            guard let traits = measured(for: song) else { return nil }
            var score = mood.score(traits)
            guard score > 0.35 else { return nil }
            // Vos habitudes comptent pour un tiers : l'ambiance reste la vôtre.
            let played = Double(plays[song.id] ?? 0) / max(maxPlays, 1)
            score += 0.25 * played
            if favourites.contains(song.id) { score += 0.12 }
            return (song, score)
        }
        return scored.sorted { $0.1 > $1.1 }.prefix(limit).map { $0.0 }
    }

    /// Un parcours : une file dont le tempo monte (ou descend) par petits pas,
    /// sans saut brutal, comme le ferait un DJ. `ascending` pour monter en puissance,
    /// sinon pour redescendre vers le sommeil.
    func journey(from songs: [Song], ascending: Bool, limit: Int = 40) -> [Song] {
        var measured = songs.compactMap { song -> (Song, Double)? in
            guard let traits = self.measured(for: song), traits.bpm > 0 else { return nil }
            return (song, traits.bpm)
        }
        guard measured.count > 2 else { return [] }
        measured.sort { ascending ? $0.1 < $1.1 : $0.1 > $1.1 }
        // On part du tempo le plus bas (ou le plus haut) et on avance par pas de 8 BPM
        // au maximum : la montée s'entend, sans cassure entre deux titres.
        var out: [Song] = []
        var last: Double?
        for (song, bpm) in measured {
            if let previous = last, abs(bpm - previous) > 8 {
                // Trop loin du titre précédent : on le garde pour plus tard.
                continue
            }
            out.append(song)
            last = bpm
            if out.count >= limit { break }
        }
        // Si le pas de 8 BPM a trop filtré, on complète dans l'ordre du tempo.
        if out.count < min(limit, 12) {
            for (song, _) in measured where !out.contains(where: { $0.id == song.id }) {
                out.append(song)
                if out.count >= limit { break }
            }
        }
        return out
    }

    static func measure(_ song: Song) -> AudioTraits? {
        guard let file = try? AVAudioFile(forReading: song.url) else { return nil }
        let format = file.processingFormat
        let rate = format.sampleRate
        guard rate > 0, file.length > Int64(rate) else { return nil }

        let wanted = AVAudioFrameCount(min(Double(file.length), rate * 60))
        // On saute l'intro (souvent silencieuse) sans dépasser la fin.
        let start = min(file.length - Int64(wanted), Int64(rate * 15))
        file.framePosition = max(0, start)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: wanted),
              (try? file.read(into: buffer, frameCount: wanted)) != nil,
              let channels = buffer.floatChannelData, buffer.frameLength > 1024 else { return nil }

        let count = Int(buffer.frameLength)
        let channelCount = Int(format.channelCount)
        var mono = [Float](repeating: 0, count: count)
        for c in 0..<channelCount {
            let data = channels[c]
            for i in 0..<count { mono[i] += data[i] }
        }
        if channelCount > 1 {
            let scale = 1 / Float(channelCount)
            for i in 0..<count { mono[i] *= scale }
        }

        // Énergie : moyenne quadratique, ramenée sur une échelle lisible.
        var sumSquares: Double = 0
        var crossings = 0
        var previous: Float = 0
        for i in 0..<count {
            let value = mono[i]
            sumSquares += Double(value * value)
            if (value >= 0) != (previous >= 0) { crossings += 1 }
            previous = value
        }
        let rms = (sumSquares / Double(count)).squareRoot()
        let energy = min(1, max(0, (log10(max(rms, 0.0001)) + 3.2) / 2.6))
        // Brillance : nombre de passages par zéro (son aigu = beaucoup de passages).
        let crossRate = Double(crossings) / Double(count) * rate
        let brightness = min(1, max(0, (log10(max(crossRate, 10)) - 2.3) / 1.4))

        let bpm = tempo(mono, rate: rate)
        let loudness = 20 * log10(max(rms, 0.00002))
        return AudioTraits(bpm: bpm, energy: energy, brightness: brightness, loudness: loudness, modified: song.modified)
    }

    /// Tempo : on suit les montées d'énergie (les frappes), puis on cherche la période qui revient.
    private static func tempo(_ samples: [Float], rate: Double) -> Double {
        let hop = 512
        let frames = samples.count / hop
        guard frames > 64 else { return 0 }
        var envelope = [Double](repeating: 0, count: frames)
        for f in 0..<frames {
            var sum: Double = 0
            let base = f * hop
            for i in base..<(base + hop) { sum += Double(abs(samples[i])) }
            envelope[f] = sum / Double(hop)
        }
        // Montées seulement : une frappe fait monter l'énergie d'un coup.
        var onsets = [Double](repeating: 0, count: frames)
        for f in 1..<frames { onsets[f] = max(0, envelope[f] - envelope[f - 1]) }
        let mean = onsets.reduce(0, +) / Double(frames)
        for f in 0..<frames { onsets[f] -= mean }

        let perFrame = rate / Double(hop)           // trames par seconde
        let minLag = max(2, Int((perFrame * 60 / 190).rounded()))   // 190 BPM
        let maxLag = min(frames / 2, Int((perFrame * 60 / 55).rounded()))  // 55 BPM
        guard maxLag > minLag else { return 0 }
        var bestLag = 0
        var bestScore = 0.0
        for lag in minLag...maxLag {
            var sum = 0.0
            var i = 0
            while i + lag < frames {
                sum += onsets[i] * onsets[i + lag]
                i += 1
            }
            let score = sum / Double(frames - lag)
            if score > bestScore {
                bestScore = score
                bestLag = lag
            }
        }
        guard bestLag > 0, bestScore > 0 else { return 0 }
        var bpm = 60 * perFrame / Double(bestLag)
        // On ramène dans la plage habituelle (un tempo peut être trouvé au double ou à la moitié).
        while bpm < 70 { bpm *= 2 }
        while bpm > 180 { bpm /= 2 }
        return (bpm * 10).rounded() / 10
    }
}
