import Accelerate
import AVFoundation
import MediaPlayer
import SwiftUI
import UIKit

/// Position de lecture (observée par la barre de progression seulement).
final class EngineClock: ObservableObject {
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    var timeStamp = Date()
}

/// Spectre du son (observé par les visualiseurs seulement).
final class SpectrumMeter: ObservableObject {
    @Published var spectrum: [Float] = Array(repeating: 0, count: AudioEngine.bandCount)

    var bass: Float {
        let low = spectrum.prefix(5)
        return low.isEmpty ? 0 : low.reduce(0, +) / Float(low.count)
    }
}

/// Lecteur de Music, construit sur AVAudioEngine : égaliseur 10 bandes,
/// vitesse, spectre en temps réel (visualiseur), file de lecture, aléatoire,
/// répétition, minuteur, écran verrouillé, reprise après un appel.
final class AudioEngine: NSObject, ObservableObject {
    static let shared = AudioEngine()

    enum RepeatMode: String {
        case off, all, one
    }

    @Published private(set) var queue: [Song] = []
    @Published private(set) var index = 0
    @Published private(set) var isPlaying = false
    /// Temps et spectre vivent à part : seuls la barre de progression et les
    /// visualiseurs se redessinent souvent, pas toute l'app.
    let clock = EngineClock()
    let meter = SpectrumMeter()

    private(set) var currentTime: Double {
        get { clock.currentTime }
        set { clock.currentTime = newValue }
    }

    private(set) var duration: Double {
        get { clock.duration }
        set { if clock.duration != newValue { clock.duration = newValue } }
    }
    @Published private(set) var shuffle = false
    @Published var repeatMode: RepeatMode = .off
    @Published private(set) var rate: Float = 1
    @Published private(set) var sleepEnd: Date?
    /// Minuteur « fin du morceau » : pause à la fin du titre en cours.
    @Published private(set) var sleepAtEnd = false
    /// Tonalité en demi-tons (-6…+6), indépendante de la vitesse.
    @Published private(set) var semitones: Float = 0
    /// Boucle A–B (en secondes) sur le morceau en cours.
    @Published private(set) var loopA: Double?
    @Published private(set) var loopB: Double?
    private var loopSongID: String?
    /// Temps d'écoute pas encore enregistré (statistiques de « Découvrir »).
    private var pendingListen: Double = 0
    /// Moment du dernier relevé de currentTime (animations fluides entre deux relevés).
    private(set) var timeStamp: Date {
        get { clock.timeStamp }
        set { clock.timeStamp = newValue }
    }

    // Égaliseur
    static let bandFrequencies: [Float] = [32, 64, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]
    @Published private(set) var eqEnabled = UserDefaults.standard.bool(forKey: "eqEnabled")
    @Published private(set) var eqGains: [Float] = AudioEngine.savedGains()
    @Published private(set) var eqPreset = UserDefaults.standard.string(forKey: "eqPreset") ?? "flat"
    /// Durée du fondu enchaîné entre deux morceaux, en secondes (0 = désactivé).
    @Published private(set) var crossfade: Double = UserDefaults.standard.double(forKey: "crossfade")
    /// Tous les morceaux au même niveau sonore.
    @Published private(set) var normalizeVolume = UserDefaults.standard.object(forKey: "normalizeVolume") as? Bool ?? true
    /// Mode karaoké : la voix (milieu du spectre) est fortement baissée pour laisser la place au chant.
    @Published private(set) var karaoke = false
    /// Force de l'atténuation de la voix, 0 (rien) à 1 (maximum).
    @Published var karaokeDepth: Float = 1

    // Visualiseur : 0…1 par bande
    private(set) var spectrum: [Float] {
        get { meter.spectrum }
        set { meter.spectrum = newValue }
    }
    static let bandCount = 32
    /// Le lecteur plein écran est affiché : on calcule le spectre.
    /// App en arrière-plan (analyse du spectre suspendue).
    private var inBackground = false
    private var backgroundObservers: [NSObjectProtocol] = []

    /// Suit le passage en arrière-plan et le retour, pour couper et relancer l'analyse du spectre.
    private func watchBackground() {
        guard backgroundObservers.isEmpty else { return }
        let center = NotificationCenter.default
        backgroundObservers.append(center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.inBackground = true
            self?.updateTap()
        })
        backgroundObservers.append(center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.inBackground = false
            self?.updateTap()
        })
    }

    var spectrumWanted = false {
        didSet {
            watchBackground()
            updateTap()
        }
    }

    var onMessage: ((String) -> Void)?

    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let pitch = AVAudioUnitTimePitch()
    private let equalizer = AVAudioUnitEQ(numberOfBands: 10)
    /// Deuxième lecteur, utilisé seulement pendant le fondu enchaîné entre deux morceaux.
    private let fadeNode = AVAudioPlayerNode()
    private let fadeMixer = AVAudioMixerNode()
    private var crossFile: AVAudioFile?
    private var crossSong: Song?
    private var crossActive = false
    private var crossTimer: Timer?
    /// Fin réelle de la musique du morceau en cours (sans le silence final) et son fichier.
    private var musicEnd: Double?
    private var musicEndPath: String?
    /// Silence sauté au début du morceau lancé par le fondu enchaîné.
    private var crossStartFrame: AVAudioFramePosition = 0

    /// Repère en arrière-plan où la musique du morceau se termine (pour le fondu enchaîné).
    private func scanMusicEnd(_ song: Song) {
        guard crossfade > 0, musicEndPath != song.url.path else { return }
        musicEnd = nil
        musicEndPath = song.url.path
        let url = song.url
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let end = SilenceScan.musicEnd(of: url)
            DispatchQueue.main.async {
                guard let self, self.musicEndPath == url.path else { return }
                self.musicEnd = end
            }
        }
    }
    /// Gain appliqué au morceau en cours pour que tous sonnent au même niveau (0 = aucun).
    private var trackGainDb: Float = 0
    private var file: AVAudioFile?
    private var connectedFormat: AVAudioFormat?
    private var startFrame: AVAudioFramePosition = 0
    /// Coupe-silence : fin du son utile du morceau (0 = jusqu'au bout).
    private var silenceEnd: Double = 0

    /// Réglage « Sauter les silences » (début et fin des morceaux).
    static var skipSilence: Bool {
        UserDefaults.standard.object(forKey: "skipSilence") as? Bool ?? true
    }

    /// Début et fin du son utile, en secondes : on lit au plus les 8 premières et les
    /// 12 dernières secondes, dans une copie du fichier (sans toucher à la lecture).
    private static func audibleRange(of url: URL) -> (start: Double, end: Double)? {
        guard let file = try? AVAudioFile(forReading: url) else { return nil }
        let format = file.processingFormat
        let rate = format.sampleRate
        let total = file.length
        guard total > AVAudioFramePosition(rate * 20) else { return nil }
        let chunk: AVAudioFrameCount = 4096
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk) else { return nil }
        let threshold: Float = 0.004   // environ −48 dB

        func loud(_ buffer: AVAudioPCMBuffer) -> Int? {
            guard let data = buffer.floatChannelData else { return nil }
            let frames = Int(buffer.frameLength)
            for i in 0..<frames {
                for c in 0..<Int(format.channelCount) where abs(data[c][i]) > threshold { return i }
            }
            return nil
        }
        // Début : premier échantillon audible dans les 8 premières secondes.
        var start = 0.0
        file.framePosition = 0
        let headLimit = AVAudioFramePosition(rate * 8)
        while file.framePosition < headLimit {
            let at = file.framePosition
            guard (try? file.read(into: buffer, frameCount: chunk)) != nil, buffer.frameLength > 0 else { break }
            if let index = loud(buffer) {
                start = Double(at + AVAudioFramePosition(index)) / rate
                break
            }
            start = Double(file.framePosition) / rate
        }
        // Fin : dernier passage audible dans les 12 dernières secondes.
        var end = Double(total) / rate
        file.framePosition = max(0, total - AVAudioFramePosition(rate * 12))
        var lastLoud: AVAudioFramePosition = -1
        while file.framePosition < total {
            let at = file.framePosition
            guard (try? file.read(into: buffer, frameCount: chunk)) != nil, buffer.frameLength > 0 else { break }
            if loud(buffer) != nil { lastLoud = at + AVAudioFramePosition(buffer.frameLength) }
        }
        if lastLoud > 0 { end = Double(lastLoud) / rate + 0.3 }
        // Pas plus de 8 s retirées au début : au-delà, c'est une intro calme voulue.
        return (min(start, 8), max(end, start + 10))
    }
    private var pausedTime: Double = 0
    private var generation = 0
    private var original: [Song] = []
    private var ticker: Timer?
    private var recoveryFailures = 0
    /// Un appel (WhatsApp, téléphone, FaceTime…) occupe le son : on ne relance pas le moteur en boucle.
    private var interruptedNow = false
    /// Relances récentes du moteur : au-delà de 3 en 10 s, on s'arrête proprement (sinon le bouton
    /// lecture/pause clignote sans fin et la musique reste bloquée).
    private var recoveryTimes: [Date] = []
    /// Le moteur doit être relancé proprement à la prochaine lecture (app passée en arrière-plan,
    /// interruption…) : iOS peut le laisser « en marche » sans plus produire de son.
    private var needsRestart = false
    /// Fondu doux à la pause et à la reprise (pas de « clic », pas de coupure sèche).
    private var fadeTimer: Timer?
    private var fadeToken = 0
    private var fadeStep = 0
    private var sleepTimer: Timer?
    /// La musique jouait quand un appel (ou une alarme) l'a coupée.
    private var resumeAfterInterruption = false
    private var tapInstalled = false
    private let analyzer = SpectrumAnalyzer(bands: AudioEngine.bandCount)
    private var lastSpectrum = Date.distantPast
    private var artwork: MPMediaItemArtwork?
    private var artworkKey: String?
    private var countedPlay = false

    var current: Song? {
        queue.indices.contains(index) ? queue[index] : nil
    }

    private override init() {
        super.init()
        engine.attach(node)
        engine.attach(pitch)
        engine.attach(equalizer)
        engine.attach(fadeNode)
        engine.attach(fadeMixer)
        engine.connect(fadeNode, to: fadeMixer, format: nil)
        engine.connect(fadeMixer, to: engine.mainMixerNode, format: nil)
        connectChain(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2))
        configureEqualizer()
        configureRemoteCommands()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(interrupted(_:)),
                           name: AVAudioSession.interruptionNotification, object: nil)
        center.addObserver(self, selector: #selector(routeChanged(_:)),
                           name: AVAudioSession.routeChangeNotification, object: nil)
        center.addObserver(self, selector: #selector(configurationChanged(_:)),
                           name: .AVAudioEngineConfigurationChange, object: engine)
        center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self = self else { return }
            AudioLog.add("App en arrière-plan · lecture=\(self.isPlaying) · moteur=\(self.engine.isRunning) · t=\(Int(self.isPlaying ? self.position() : self.pausedTime))s")
            if !self.isPlaying { self.needsRestart = true }
            self.saveState()
        }
        center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self = self else { return }
            AudioLog.add("App au premier plan · lecture=\(self.isPlaying) · moteur=\(self.engine.isRunning) · t=\(Int(self.isPlaying ? self.position() : self.pausedTime))s")
        }
        center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self = self else { return }
            AudioLog.add("Services audio d'iOS réinitialisés")
            self.needsRestart = true
            if self.isPlaying {
                self.pause()
                self.resume()
            }
        }
        if let saved = UserDefaults.standard.string(forKey: "repeatMode"), let mode = RepeatMode(rawValue: saved) {
            repeatMode = mode
        }
    }

    // MARK: - Lecture

    func play(_ songs: [Song], start: Int = 0, shuffled: Bool = false) {
        guard !songs.isEmpty else { return }
        let first = songs.indices.contains(start) ? songs[start] : songs[0]
        // Le morceau touché est déjà celui en cours (souvent en pause) : on reprend là où il
        // en était au lieu de le recommencer depuis le début.
        if !shuffled, let now = current, now.id == first.id {
            original = songs
            shuffle = false
            queue = songs
            index = queue.firstIndex(where: { $0.id == first.id }) ?? 0
            AudioLog.add("Morceau en cours touché : reprise à t=\(Int(isPlaying ? position() : pausedTime))s")
            saveState()
            if !isPlaying || !engine.isRunning { resume() }
            return
        }
        original = songs
        shuffle = shuffled
        if shuffled {
            queue = [first] + songs.filter { $0.id != first.id }.shuffled()
        } else {
            queue = songs
        }
        index = queue.firstIndex(where: { $0.id == first.id }) ?? 0
        load(play: true)
    }

    func toggleShuffle() {
        shuffle.toggle()
        guard let now = current else { return }
        if shuffle {
            queue = [now] + original.filter { $0.id != now.id }.shuffled()
            index = 0
        } else {
            queue = original
            index = queue.firstIndex(where: { $0.id == now.id }) ?? 0
        }
        saveState()
    }

    func cycleRepeat() {
        switch repeatMode {
        case .off: repeatMode = .all
        case .all: repeatMode = .one
        case .one: repeatMode = .off
        }
        UserDefaults.standard.set(repeatMode.rawValue, forKey: "repeatMode")
    }

    func toggle() {
        if isPlaying && engine.isRunning { pause(release: true) } else { resume() }
    }

    func resume() {
        guard current != nil else { return }
        // Lecture demandée : iOS n'envoie pas toujours « fin d'interruption » après un appel.
        interruptedNow = false
        guard file != nil else {
            load(play: true, at: pausedTime)
            return
        }
        // Déjà « en lecture » (moteur coupé par iOS) : on repart de la dernière position lue.
        if isPlaying { pausedTime = currentTime }
        AudioLog.add("Lecture demandée · t=\(Int(pausedTime))s · moteur=\(engine.isRunning) · relance=\(needsRestart) · app=\(appStateName())")
        guard activateSession() else {
            // iOS refuse parfois la première demande (app réveillée par l'écran verrouillé) : on réessaie.
            stayAwake(3)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                guard let self = self, !self.isPlaying, self.activateSession() else { return }
                self.startPlayback()
            }
            return
        }
        startPlayback()
    }

    /// Démarre le son depuis pausedTime. Après un passage en arrière-plan, le moteur est
    /// toujours arrêté puis relancé : iOS peut le dire « en marche » alors qu'il ne joue plus rien.
    private func startPlayback() {
        guard let file = file else { return }
        let background = UIApplication.shared.applicationState != .active
        if needsRestart || background || !engine.isRunning {
            engine.stop()
            schedule(from: AVAudioFramePosition(pausedTime * file.processingFormat.sampleRate))
            needsRestart = false
        }
        guard startEngine() else {
            // Dernier recours : remise à zéro complète du moteur, puis nouvel essai.
            engine.reset()
            schedule(from: AVAudioFramePosition(pausedTime * file.processingFormat.sampleRate))
            guard startEngine() else {
                AudioLog.add("Échec : le moteur ne démarre pas")
                isPlaying = false
                updateNowPlaying()
                return
            }
            node.play()
            didStartPlaying()
            return
        }
        node.play()
        didStartPlaying()
    }

    private func didStartPlaying() {
        if UIApplication.shared.applicationState == .active {
            engine.mainMixerNode.outputVolume = 0
            fade(to: 1, duration: 0.25)
        } else {
            cancelFade()
        }
        isPlaying = true
        currentTime = pausedTime
        recoveryFailures = 0
        startClock()
        updateNowPlaying()
        AudioLog.add("Lecture en cours · moteur=\(engine.isRunning) · nœud=\(node.isPlaying)")
    }

    private func appStateName() -> String {
        switch UIApplication.shared.applicationState {
        case .active: return "active"
        case .inactive: return "inactive"
        case .background: return "arrière-plan"
        @unknown default: return "?"
        }
    }

    /// `release` : pause demandée par la personne (bouton de l'app, écran verrouillé, Centre de contrôle,
    /// écouteurs). Le son est alors rendu à iOS ; pas quand un jeu ou un extrait prend la suite dans l'app.
    func pause(release: Bool = false) {
        guard isPlaying || engine.isRunning else {
            // Déjà en pause : on redit l'état à iOS, au cas où le Centre de contrôle montrerait autre chose.
            updateNowPlaying()
            return
        }
        stopCrossfade()
        pausedTime = position()
        AudioLog.add("Pause · t=\(Int(pausedTime))s")
        currentTime = pausedTime
        isPlaying = false
        stopClock()
        flushListening()
        updateNowPlaying()
        saveState()
        if UIApplication.shared.applicationState == .active && engine.isRunning {
            fade(to: 0, duration: 0.2) { [weak self] in self?.settle(release: release) }
        } else {
            stayAwake(2)
            cancelFade()
            settle(release: release)
        }
    }

    /// Plus rien ne joue : le moteur s'arrête pour de bon. Tant qu'il tournait à vide, iOS croyait que la
    /// musique jouait encore : le Centre de contrôle affichait « pause », et le bouton n'y répondait plus.
    private func settle(release: Bool) {
        guard !isPlaying else { return }
        node.pause()
        engine.pause()
        engine.mainMixerNode.outputVolume = 1
        let session = AVAudioSession.sharedInstance()
        if release, session.category == .playback {
            do { try session.setActive(false) } catch { AudioLog.add("Son non rendu à iOS : \((error as NSError).code)") }
        }
        updateNowPlaying()
    }

    /// Quelques secondes pour finir (pause, reprise) quand l'app est en arrière-plan : sinon iOS la fige au milieu.
    private func stayAwake(_ seconds: Double) {
        guard UIApplication.shared.applicationState != .active else { return }
        var task = UIBackgroundTaskIdentifier.invalid
        let end = {
            guard task != .invalid else { return }
            UIApplication.shared.endBackgroundTask(task)
            task = .invalid
        }
        task = UIApplication.shared.beginBackgroundTask(withName: "Music audio") { end() }
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { end() }
    }

    private func cancelFade() {
        fadeToken += 1
        fadeTimer?.invalidate()
        fadeTimer = nil
        engine.mainMixerNode.outputVolume = 1
    }

    private func fade(to target: Float, duration: Double, completion: (() -> Void)? = nil) {
        fadeTimer?.invalidate()
        fadeToken += 1
        let token = fadeToken
        let mixer = engine.mainMixerNode
        let start = mixer.outputVolume
        let steps = 10
        fadeStep = 0
        let timer = Timer(timeInterval: duration / Double(steps), repeats: true) { [weak self] timer in
            guard let self = self, self.fadeToken == token else {
                timer.invalidate()
                return
            }
            self.fadeStep += 1
            let step = self.fadeStep
            mixer.outputVolume = start + (target - start) * Float(step) / Float(steps)
            if step >= steps {
                timer.invalidate()
                self.fadeTimer = nil
                completion?()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        fadeTimer = timer
    }

    func next() {
        guard !queue.isEmpty else { return }
        if index + 1 < queue.count {
            index += 1
        } else if repeatMode == .off {
            seek(to: 0)
            pause()
            return
        } else {
            index = 0
        }
        load(play: true)
    }

    func previous() {
        if position() > 3 || index == 0 {
            seek(to: 0)
            return
        }
        index -= 1
        load(play: true)
    }

    func jump(to offset: Int) {
        guard queue.indices.contains(offset) else { return }
        index = offset
        load(play: true)
    }

    func playNext(_ song: Song) {
        if queue.isEmpty {
            play([song])
            return
        }
        queue.insert(song, at: min(index + 1, queue.count))
        original.append(song)
        saveState()
    }

    func addToQueue(_ songs: [Song]) {
        if queue.isEmpty {
            play(songs)
            return
        }
        queue.append(contentsOf: songs)
        original.append(contentsOf: songs)
        saveState()
    }

    func removeFromQueue(at offsets: IndexSet) {
        let now = current
        for offset in offsets.sorted(by: >) where offset != index && queue.indices.contains(offset) {
            queue.remove(at: offset)
        }
        index = queue.firstIndex(where: { $0.id == now?.id }) ?? 0
        saveState()
    }

    func moveInQueue(from source: IndexSet, to destination: Int) {
        let now = current
        queue.move(fromOffsets: source, toOffset: destination)
        index = queue.firstIndex(where: { $0.id == now?.id }) ?? 0
        saveState()
    }

    func seek(to seconds: Double) {
        stopCrossfade()
        guard let file = file else {
            pausedTime = max(0, seconds)
            currentTime = pausedTime
            return
        }
        let sampleRate = file.processingFormat.sampleRate
        let target = max(0, min(seconds, max(0, duration - 0.25)))
        let wasPlaying = isPlaying
        schedule(from: AVAudioFramePosition(target * sampleRate))
        pausedTime = target
        currentTime = target
        timeStamp = Date()
        if wasPlaying {
            startEngine()
            node.play()
        }
        updateNowPlaying()
    }

    func skip(by seconds: Double) {
        seek(to: position() + seconds)
    }

    func setRate(_ value: Float) {
        rate = value
        pitch.rate = value
        updateNowPlaying()
    }

    /// Change la tonalité sans toucher à la vitesse (karaoké, transposition).
    func setPitch(semitones value: Float) {
        let clamped = max(-6, min(6, value))
        semitones = clamped
        pitch.pitch = clamped * 100
    }

    /// Boucle A–B : 1er appui = A, 2e = B, 3e = arrêt de la boucle.
    func cycleLoop() {
        let now = position()
        if loopA == nil {
            loopA = now
            loopB = nil
        } else if loopB == nil {
            guard let a = loopA else { return }
            if now <= a + 1 {
                // B trop près (ou avant) A : on reprend A ici.
                loopA = now
                return
            }
            loopB = now
            seek(to: a)
        } else {
            clearLoop()
        }
    }

    func clearLoop() {
        loopA = nil
        loopB = nil
    }

    /// Format du fichier en cours (fiche d'informations).
    var fileFormatInfo: (sampleRate: Double, channels: Int)? {
        guard let file = file else { return nil }
        return (file.fileFormat.sampleRate, Int(file.fileFormat.channelCount))
    }

    private func flushListening() {
        guard pendingListen >= 1 else { return }
        LibraryStore.shared.addListening(seconds: pendingListen)
        pendingListen = 0
    }

    func stop() {
        generation += 1
        node.stop()
        file = nil
        queue = []
        original = []
        index = 0
        isPlaying = false
        currentTime = 0
        duration = 0
        stopClock()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        saveState()
    }

    /// Un fichier a été supprimé : on le retire de la file.
    func forget(_ song: Song) {
        guard queue.contains(where: { $0.id == song.id }) else { return }
        if current?.id == song.id {
            stop()
            return
        }
        let now = current
        queue.removeAll { $0.id == song.id }
        original.removeAll { $0.id == song.id }
        index = queue.firstIndex(where: { $0.id == now?.id }) ?? 0
    }

    // MARK: - Moteur

    private func load(play: Bool, at requested: Double = 0) {
        var time = requested
        // Le fondu enchaîné a déjà commencé ce morceau : on reprend exactement où il en est.
        if crossActive, play, requested == 0, let upcoming = crossSong, upcoming.id == current?.id {
            let skipped = crossFile.map { Double(crossStartFrame) / $0.processingFormat.sampleRate } ?? 0
            time = skipped + crossElapsed() + 0.05
        }
        stopCrossfade()
        cancelFade()
        AudioLog.add("Chargement · lecture=\(play) · t=\(Int(time))s · n°\(index + 1)")
        guard let song = current else { return }
        scanMusicEnd(song)
        if loopSongID != song.id {
            loopSongID = song.id
            if loopA != nil || loopB != nil {
                loopA = nil
                loopB = nil
            }
        }
        if song.isIpod && !FileManager.default.fileExists(atPath: song.url.path) {
            // Morceau de l'app Musique : Music en prépare d'abord une copie lisible.
            generation += 1
            let token = generation
            node.stop()
            file = nil
            isPlaying = false
            pausedTime = max(0, time)
            currentTime = pausedTime
            LibraryStore.shared.prepare(song) { [weak self] ok in
                guard let self = self, self.generation == token, self.current?.id == song.id else { return }
                if ok {
                    self.load(play: play, at: time)
                } else {
                    self.onMessage?(L("Lecture impossible : « {title} ».", ["title": song.title]))
                    if play && self.index + 1 < self.queue.count {
                        self.index += 1
                        self.load(play: true)
                    }
                }
            }
            return
        }
        let opened: AVAudioFile
        do {
            opened = try AVAudioFile(forReading: song.url)
        } catch {
            onMessage?(L("Lecture impossible : « {title} ».", ["title": song.title]))
            if index + 1 < queue.count {
                index += 1
                load(play: play)
            } else {
                isPlaying = false
            }
            return
        }
        generation += 1
        node.stop()
        file = opened
        let format = opened.processingFormat
        if connectedFormat == nil || connectedFormat?.sampleRate != format.sampleRate
            || connectedFormat?.channelCount != format.channelCount {
            let tapWasOn = tapInstalled
            if tapWasOn {
                engine.mainMixerNode.removeTap(onBus: 0)
                tapInstalled = false
            }
            engine.stop()
            connectChain(format)
            if tapWasOn { updateTap() }
        }
        duration = Double(opened.length) / format.sampleRate
        applyTrackGain(for: song)
        // Coupe-silence : on démarre au premier son, on passe au suivant après le dernier.
        silenceEnd = 0
        if AudioEngine.skipSilence, let range = AudioEngine.audibleRange(of: song.url) {
            if time < 0.05, range.start > 0.4 { time = max(0, range.start - 0.1) }
            if range.end < duration - 1.5 { silenceEnd = range.end }
        }
        let begin = min(max(0, time), max(0, duration - 0.5))
        schedule(from: AVAudioFramePosition(begin * format.sampleRate))
        pausedTime = begin
        currentTime = begin
        timeStamp = Date()
        countedPlay = false
        if play {
            activateSession()
            startEngine()
            node.play()
            isPlaying = true
            startClock()
        } else {
            isPlaying = false
        }
        loadArtwork(for: song)
        updateNowPlaying()
        saveState()
    }

    /// Lecteur → vitesse → égaliseur → mixeur, au format du fichier.
    private func connectChain(_ format: AVAudioFormat?) {
        engine.disconnectNodeOutput(node)
        engine.disconnectNodeOutput(pitch)
        engine.disconnectNodeOutput(equalizer)
        engine.connect(node, to: pitch, format: format)
        engine.connect(pitch, to: equalizer, format: format)
        engine.connect(equalizer, to: engine.mainMixerNode, format: format)
        connectedFormat = format
    }

    private func schedule(from frame: AVAudioFramePosition) {
        guard let file = file else { return }
        generation += 1
        let token = generation
        node.stop()
        let start = max(0, min(frame, file.length))
        startFrame = start
        let remaining = file.length - start
        guard remaining > 0 else { return }
        node.scheduleSegment(file, startingFrame: start, frameCount: AVAudioFrameCount(remaining), at: nil,
                             completionCallbackType: .dataPlayedBack) { [weak self] _ in
            DispatchQueue.main.async {
                // Ce rappel arrive aussi quand iOS arrête le son (app en arrière-plan, appel…) :
                // on ne passe au morceau suivant que si la lecture allait vraiment jusqu'au bout.
                guard let self = self, self.generation == token, self.isPlaying, self.engine.isRunning,
                      // Rappel aussi envoyé quand iOS arrête le lecteur : on ne passe au suivant
                      // que si le morceau est vraiment arrivé à la fin (sinon : sauts de morceaux).
                      self.duration > 0, self.position() >= self.duration - 1.0 else { return }
                AudioLog.add("Fin du morceau n°\(self.index + 1)")
                self.finished()
            }
        }
    }

    @discardableResult
    private func startEngine() -> Bool {
        guard !engine.isRunning else { return true }
        engine.prepare()
        do {
            try engine.start()
            return true
        } catch {
            AudioLog.add("Moteur non démarré : \((error as NSError).code)")
            onMessage?(L("Le son n'a pas pu démarrer. Réessayez."))
            return false
        }
    }

    /// Position réelle de lecture (en secondes).
    private func position() -> Double {
        guard isPlaying else { return pausedTime }
        // Moteur arrêté par iOS : on garde la dernière position lue (et non le début du morceau).
        guard let file = file, engine.isRunning, let nodeTime = node.lastRenderTime,
              let playerTime = node.playerTime(forNodeTime: nodeTime) else { return currentTime }
        let seconds = Double(startFrame + playerTime.sampleTime) / file.processingFormat.sampleRate
        return max(0, min(seconds, duration))
    }

    private func finished() {
        if let song = current, !countedPlay {
            LibraryStore.shared.recordPlay(song)
            countedPlay = true
        }
        if sleepAtEnd {
            // Minuteur « fin du morceau » : on s'arrête ici, prêt sur le titre suivant.
            sleepAtEnd = false
            isPlaying = false
            stopClock()
            flushListening()
            if index + 1 < queue.count && repeatMode != .one {
                index += 1
                load(play: false)
            } else {
                schedule(from: 0)
                pausedTime = 0
                currentTime = 0
                updateNowPlaying()
                saveState()
            }
            onMessage?(L("Minuteur de sommeil : lecture mise en pause."))
            return
        }
        if repeatMode == .one {
            schedule(from: 0)
            pausedTime = 0
            currentTime = 0
            countedPlay = false
            node.play()
            updateNowPlaying()
            return
        }
        if index + 1 < queue.count || repeatMode == .all {
            next()
        } else if AutoQueue.enabled, let suite = AutoQueue.next(after: current, avoiding: queue) {
            // Suite automatique : la file continue avec un titre proche au lieu de s'arrêter.
            queue.append(suite)
            original.append(suite)
            index = queue.count - 1
            load(play: true)
        } else {
            isPlaying = false
            stopClock()
            schedule(from: 0)
            pausedTime = 0
            currentTime = 0
            settle(release: true)
            saveState()
        }
    }

    private func startClock() {
        ticker?.invalidate()
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            // iOS a coupé le son sans prévenir : on passe en pause à la bonne position.
            if self.isPlaying && !self.engine.isRunning {
                self.recoverEngine(resume: true)
                return
            }
            self.currentTime = self.position()
            if self.node.isPlaying {
                self.pendingListen += 0.25
                if self.pendingListen >= 30 { self.flushListening() }
            }
            // Boucle A–B : retour au point A.
            if let a = self.loopA, let b = self.loopB, self.currentTime >= b {
                self.seek(to: a)
                return
            }
            // Fin du morceau détectée par la position (au cas où iOS n'envoie pas le rappel).
            if self.duration > 1, self.currentTime >= self.duration - 0.05, self.node.isPlaying {
                AudioLog.add("Fin du morceau n°\(self.index + 1) (position)")
                self.finished()
                return
            }
            // Coupe-silence : le reste du morceau n'est que du silence.
            if self.silenceEnd > 0, self.currentTime >= self.silenceEnd, self.node.isPlaying,
               self.loopA == nil, self.repeatMode != .one {
                AudioLog.add("Fin du morceau n°\(self.index + 1) (silence)")
                self.finished()
                return
            }
            self.timeStamp = Date()
            self.maybeStartCrossfade()
            if !self.countedPlay, self.currentTime > min(30, self.duration * 0.5), let song = self.current {
                self.countedPlay = true
                LibraryStore.shared.recordPlay(song)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    private func stopClock() {
        ticker?.invalidate()
        ticker = nil
    }

    @discardableResult
    private func activateSession() -> Bool {
        let session = AVAudioSession.sharedInstance()
        do {
            if session.category != .playback {
                try session.setCategory(.playback, mode: .default, options: [])
            }
            try session.setActive(true)
            return true
        } catch {
            AudioLog.add("Session audio refusée : \((error as NSError).code)")
            return false
        }
    }

    @objc private func interrupted(_ notification: Notification) {
        guard let info = notification.userInfo,
              let raw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        DispatchQueue.main.async {
            let reason = (info[AVAudioSessionInterruptionReasonKey] as? UInt).map { String($0) } ?? "-"
            AudioLog.add("Interruption \(type == .began ? "début" : "fin") · raison=\(reason) · lecture=\(self.isPlaying)")
            if type == .began {
                self.needsRestart = true
                // iOS envoie aussi « début d'interruption » quand l'app était simplement suspendue
                // (musique en pause, app quittée) : ce n'est pas un appel, on ne touche à rien.
                if let reasonRaw = info[AVAudioSessionInterruptionReasonKey] as? UInt,
                   AVAudioSession.InterruptionReason(rawValue: reasonRaw) == .appWasSuspended {
                    return
                }
                self.interruptedNow = true
                self.resumeAfterInterruption = self.isPlaying
                if self.isPlaying { self.pause() }
            } else {
                self.interruptedNow = false
                self.recoveryTimes = []
                let options = AVAudioSession.InterruptionOptions(
                    rawValue: info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
                // On ne relance que si la musique jouait avant l'appel (pas si vous l'aviez mise en pause).
                if options.contains(.shouldResume) && self.resumeAfterInterruption && self.current != nil {
                    self.resume()
                }
                self.resumeAfterInterruption = false
            }
        }
    }

    @objc private func routeChanged(_ notification: Notification) {
        guard let raw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable else { return }
        DispatchQueue.main.async {
            AudioLog.add("Écouteurs débranchés")
            if self.isPlaying { self.pause(release: true) }
        }
    }

    /// Changement de sortie (casque, Bluetooth…) : le moteur s'arrête, on le relance au même endroit.
    @objc private func configurationChanged(_ notification: Notification) {
        DispatchQueue.main.async {
            // iOS envoie aussi cette notification quand le moteur vient d'être (re)démarré :
            // si tout tourne, on ne touche à rien (sinon le bouton lecture/pause clignote).
            guard self.file != nil else { return }
            AudioLog.add("Configuration audio changée · moteur=\(self.engine.isRunning) · nœud=\(self.node.isPlaying) · lecture=\(self.isPlaying)")
            // Le lecteur a pu perdre son morceau : il sera reprogrammé à la prochaine lecture.
            self.needsRestart = true
            // Tout tourne (cas d'un redémarrage) : rien à faire, sinon on boucle.
            if self.engine.isRunning && (self.node.isPlaying || !self.isPlaying) { return }
            self.recoverEngine(resume: self.isPlaying)
        }
    }

    /// Le moteur a été arrêté par iOS (casque, Bluetooth, app en arrière-plan…) :
    /// on le relance au même endroit, sans recharger le morceau ni changer l'état lecture/pause.
    private func recoverEngine(resume: Bool) {
        guard let file = file else { return }
        AudioLog.add("Moteur arrêté par iOS · reprise=\(resume) · t=\(Int(resume ? currentTime : pausedTime))s")
        let time = resume ? currentTime : pausedTime
        schedule(from: AVAudioFramePosition(time * file.processingFormat.sampleRate))
        pausedTime = time
        currentTime = time
        if resume {
            let now = Date()
            recoveryTimes = recoveryTimes.filter { now.timeIntervalSince($0) < 10 } + [now]
            // Appel en cours, ou relances en boucle : pause propre, à la bonne position.
            if interruptedNow || recoveryTimes.count > 3 {
                AudioLog.add(interruptedNow ? "Son occupé par un appel : pause" : "Relances en boucle évitées : pause")
                if interruptedNow { resumeAfterInterruption = true }
                recoveryTimes = []
                isPlaying = false
                needsRestart = true
                stopClock()
                settle(release: false)
                saveState()
                return
            }
        }
        guard resume else {
            updateNowPlaying()
            return
        }
        cancelFade()
        activateSession()
        if startEngine() {
            node.play()
            recoveryFailures = 0
            updateNowPlaying()
        } else {
            recoveryFailures += 1
            if recoveryFailures >= 3 {
                recoveryFailures = 0
                isPlaying = false
                stopClock()
                settle(release: false)
                saveState()
            }
        }
    }

    // MARK: - Égaliseur

    static let presets: [(id: String, name: String, gains: [Float])] = [
        ("flat", "Neutre", [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
        ("bass", "Basses+", [6, 5, 4, 2, 0, 0, 0, 0, 0, 0]),
        ("superbass", "Super basses", [9, 8, 6, 3, 0, -1, -1, 0, 0, 0]),
        ("treble", "Aigus+", [0, 0, 0, 0, 0, 1, 3, 4, 5, 6]),
        ("vocal", "Voix", [-2, -2, -1, 1, 3, 4, 3, 1, 0, -1]),
        ("pop", "Pop", [-1, 1, 3, 4, 3, 0, -1, -1, 1, 2]),
        ("rock", "Rock", [5, 4, 2, -1, -2, -1, 2, 3, 4, 4]),
        ("hiphop", "Hip-hop", [6, 5, 2, 3, -1, -1, 1, 0, 2, 3]),
        ("electro", "Électro", [5, 4, 1, 0, -2, 2, 1, 2, 4, 5]),
        ("jazz", "Jazz", [3, 2, 1, 2, -2, -2, 0, 1, 3, 3]),
        ("classical", "Classique", [4, 3, 2, 1, -1, -1, 0, 2, 3, 4]),
        ("acoustic", "Acoustique", [4, 3, 2, 1, 1, 1, 2, 3, 2, 2]),
        ("night", "Nuit (doux)", [-2, -1, 0, 1, 1, 1, 0, -2, -4, -5]),
    ]

    private static func savedGains() -> [Float] {
        let saved = UserDefaults.standard.array(forKey: "eqGains") as? [Float] ?? []
        return saved.count == 10 ? saved : Array(repeating: 0, count: 10)
    }

    private func configureEqualizer() {
        for (offset, band) in equalizer.bands.enumerated() {
            band.frequency = AudioEngine.bandFrequencies[offset]
            band.bandwidth = 1
            if offset == 0 {
                band.filterType = .lowShelf
            } else if offset == equalizer.bands.count - 1 {
                band.filterType = .highShelf
            } else {
                band.filterType = .parametric
            }
            band.bypass = false
        }
        applyEqualizer()
    }

    /// Creux dans les fréquences de la voix (250 Hz à 4 kHz), utilisé par le mode karaoké.
    private static let karaokeCurve: [Float] = [0, 0, -1, -5, -9, -10, -7, -3, 0, 0]

    private func applyEqualizer() {
        let depth = max(0, min(1, karaokeDepth))
        for (offset, band) in equalizer.bands.enumerated() {
            let base = eqEnabled ? eqGains[offset] : 0
            band.gain = karaoke ? base + AudioEngine.karaokeCurve[offset] * depth : base
        }
        // Évite la saturation quand on monte beaucoup les basses, et ajoute le gain du morceau.
        let peak = eqEnabled ? (eqGains.max() ?? 0) : 0
        let headroom: Float = peak > 3 ? -(peak - 3) * 0.6 : 0
        equalizer.globalGain = max(-24, min(12, headroom + trackGainDb))
    }

    func setKaraoke(_ on: Bool) {
        karaoke = on
        applyEqualizer()
    }

    func setKaraokeDepth(_ value: Float) {
        karaokeDepth = max(0, min(1, value))
        applyEqualizer()
    }

    func setEqualizer(enabled: Bool) {
        eqEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "eqEnabled")
        applyEqualizer()
    }

    func setGain(_ gain: Float, band: Int) {
        guard eqGains.indices.contains(band) else { return }
        eqGains[band] = max(-12, min(12, gain))
        eqPreset = "custom"
        if !eqEnabled { eqEnabled = true }
        saveEqualizer()
    }

    func applyPreset(_ id: String) {
        guard let preset = AudioEngine.presets.first(where: { $0.id == id }) else { return }
        eqGains = preset.gains
        eqPreset = id
        eqEnabled = true
        saveEqualizer()
    }

    private func saveEqualizer() {
        UserDefaults.standard.set(eqEnabled, forKey: "eqEnabled")
        UserDefaults.standard.set(eqGains, forKey: "eqGains")
        UserDefaults.standard.set(eqPreset, forKey: "eqPreset")
        applyEqualizer()
    }

    // MARK: - Fondu enchaîné et volume égalisé

    func setCrossfade(_ seconds: Double) {
        crossfade = max(0, min(12, seconds))
        UserDefaults.standard.set(crossfade, forKey: "crossfade")
        if crossfade == 0 { stopCrossfade() }
    }

    func setNormalizeVolume(_ on: Bool) {
        normalizeVolume = on
        UserDefaults.standard.set(on, forKey: "normalizeVolume")
        if let song = current { applyTrackGain(for: song) }
    }

    /// Met tous les morceaux au même niveau, d'après le volume mesuré par l'analyse.
    private func applyTrackGain(for song: Song) {
        var gain: Float = 0
        if normalizeVolume, let loudness = AudioAnalysis.shared.measured(for: song)?.loudness, loudness < 0 {
            gain = Float(max(-8, min(8, -18 - loudness)))
        }
        trackGainDb = gain
        applyEqualizer()
    }

    /// Temps déjà joué par le deuxième lecteur (le morceau suivant), en secondes.
    private func crossElapsed() -> Double {
        guard let file = crossFile, let render = fadeNode.lastRenderTime,
              let played = fadeNode.playerTime(forNodeTime: render) else { return 0 }
        return max(0, Double(played.sampleTime) / file.processingFormat.sampleRate)
    }

    private func stopCrossfade() {
        crossTimer?.invalidate()
        crossTimer = nil
        if crossActive { fadeNode.stop() }
        fadeNode.volume = 0
        node.volume = 1
        crossActive = false
        crossFile = nil
        crossSong = nil
    }

    /// Démarre le morceau suivant en douceur pendant que celui en cours se termine.
    private func maybeStartCrossfade() {
        guard crossfade > 0, isPlaying, !crossActive, duration > 2, repeatMode != .one,
              loopA == nil, loopB == nil, !sleepAtEnd, let song = current else { return }
        // Fin réelle de la musique (silence final ignoré), repérée en arrière-plan au chargement.
        let end = (musicEndPath == song.url.path ? musicEnd : nil) ?? duration
        let remaining = end - position()
        guard remaining > 0.5, remaining <= crossfade else { return }
        var upcoming: Song?
        if index + 1 < queue.count {
            upcoming = queue[index + 1]
        } else if repeatMode == .all, queue.count > 1 {
            upcoming = queue.first
        } else if AutoQueue.enabled, let suite = AutoQueue.next(after: song, avoiding: queue) {
            // On fixe tout de suite la suite automatique pour que la fin du morceau mène bien là.
            queue.append(suite)
            original.append(suite)
            upcoming = suite
        }
        guard let next = upcoming, FileManager.default.fileExists(atPath: next.url.path),
              let opened = try? AVAudioFile(forReading: next.url), opened.length > 0 else { return }
        crossFile = opened
        crossSong = next
        crossActive = true
        fadeNode.volume = 0
        // Le morceau suivant démarre directement sur la musique (silence du début sauté).
        let skip = SilenceScan.musicStart(of: opened)
        crossStartFrame = skip
        let frames = AVAudioFrameCount(min(opened.length - skip, Int64(opened.processingFormat.sampleRate * 60)))
        fadeNode.scheduleSegment(opened, startingFrame: skip, frameCount: frames, at: nil,
                                 completionCallbackType: .dataPlayedBack) { _ in }
        startEngine()
        fadeNode.play()
        AudioLog.add("Fondu enchaîné vers « \(next.title) »")
        rampCrossfade(over: min(crossfade, remaining))
    }

    /// Monte le morceau suivant et baisse celui en cours, pas à pas.
    private func rampCrossfade(over seconds: Double) {
        crossTimer?.invalidate()
        let steps = max(8, Int(seconds * 12))
        var step = 0
        let timer = Timer(timeInterval: seconds / Double(steps), repeats: true) { [weak self] timer in
            guard let self = self, self.crossActive else {
                timer.invalidate()
                return
            }
            step += 1
            let ratio = Float(min(1, Double(step) / Double(steps)))
            self.fadeNode.volume = ratio
            self.node.volume = 1 - ratio
            if step >= steps { timer.invalidate() }
        }
        RunLoop.main.add(timer, forMode: .common)
        crossTimer = timer
    }

    // MARK: - Spectre (visualiseur)

    private func updateTap() {
        // Écran éteint ou app en arrière-plan : aucun visualiseur n'est visible, l'analyse s'arrête
        // (elle tournait pour rien et faisait chauffer le téléphone pendant l'écoute).
        let wanted = spectrumWanted && !inBackground
        if wanted && !tapInstalled {
            let mixer = engine.mainMixerNode
            let format = mixer.outputFormat(forBus: 0)
            guard format.sampleRate > 0 else { return }
            mixer.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
                guard let self = self else { return }
                let bands = self.analyzer.analyze(buffer)
                guard !bands.isEmpty else { return }
                DispatchQueue.main.async {
                    guard Date().timeIntervalSince(self.lastSpectrum) > 0.03 else { return }
                    self.lastSpectrum = Date()
                    var smoothed = self.spectrum
                    for offset in smoothed.indices where offset < bands.count {
                        let value = bands[offset]
                        smoothed[offset] = value > smoothed[offset] ? value : smoothed[offset] * 0.8 + value * 0.2
                    }
                    self.spectrum = smoothed
                }
            }
            tapInstalled = true
        } else if !wanted && tapInstalled {
            engine.mainMixerNode.removeTap(onBus: 0)
            tapInstalled = false
            spectrum = Array(repeating: 0, count: AudioEngine.bandCount)
        }
    }

    /// Niveau des basses (0…1), pour faire « respirer » les animations.
    var bass: Float {
        let low = spectrum.prefix(5)
        return low.isEmpty ? 0 : low.reduce(0, +) / Float(low.count)
    }

    // MARK: - Minuteur de sommeil

    func setSleepTimer(minutes: Int) {
        sleepTimer?.invalidate()
        sleepTimer = nil
        sleepEnd = nil
        sleepAtEnd = false
        if minutes < 0 {
            // -1 : pause à la fin du morceau en cours.
            sleepAtEnd = true
            return
        }
        guard minutes > 0 else { return }
        sleepEnd = Date().addingTimeInterval(Double(minutes) * 60)
        sleepTimer = Timer.scheduledTimer(withTimeInterval: Double(minutes) * 60, repeats: false) { [weak self] fired in
            guard let self = self else { return }
            self.sleepEnd = nil
            // Le son baisse doucement pendant 6 s avant la pause (pas de réveil en sursaut).
            guard self.isPlaying, self.engine.isRunning else {
                self.pause()
                return
            }
            self.fade(to: 0, duration: 6) { [weak self] in
                guard let self = self, self.isPlaying else { return }
                self.pause()
                self.onMessage?(L("Minuteur de sommeil : lecture mise en pause."))
            }
            // Le fondu peut être annulé (morceau suivant qui se charge…) : la pause a lieu quand même.
            DispatchQueue.main.asyncAfter(deadline: .now() + 6.5) { [weak self] in
                guard let self = self, self.isPlaying, self.sleepTimer === fired else { return }
                self.sleepTimer = nil
                self.pause()
                self.onMessage?(L("Minuteur de sommeil : lecture mise en pause."))
            }
        }
    }

    // MARK: - Reprise au lancement

    private func saveState() {
        let defaults = UserDefaults.standard
        defaults.set(queue.map { $0.id }, forKey: "queueIDs")
        defaults.set(index, forKey: "queueIndex")
        defaults.set(isPlaying ? position() : pausedTime, forKey: "queueTime")
    }

    func saveForBackground() {
        flushListening()
        saveState()
    }

    /// Retrouve la file et la position de la dernière fois (sans lancer la lecture).
    func restore(from library: LibraryStore) {
        guard queue.isEmpty else { return }
        let defaults = UserDefaults.standard
        let ids = defaults.stringArray(forKey: "queueIDs") ?? []
        let songs = ids.compactMap { library.song($0) }
        guard !songs.isEmpty else { return }
        original = songs
        queue = songs
        index = min(max(0, defaults.integer(forKey: "queueIndex")), songs.count - 1)
        load(play: false, at: defaults.double(forKey: "queueTime"))
    }

    // MARK: - Écran verrouillé et Centre de contrôle

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            self?.resume()
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            self?.pause(release: true)
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            self?.toggle()
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            self?.next()
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            self?.previous()
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            self?.seek(to: event.positionTime)
            return .success
        }
        // Favori : iOS l'affiche dans le menu « … » du lecteur de l'écran verrouillé
        // (et sur la montre, CarPlay…).
        center.likeCommand.isEnabled = true
        center.likeCommand.localizedTitle = L("Favori")
        center.likeCommand.localizedShortTitle = L("Favori")
        center.likeCommand.addTarget { [weak self] _ in
            guard let song = self?.current else { return .noActionableNowPlayingItem }
            LibraryStore.shared.toggleFavorite(song)
            self?.updateRemoteState()
            return .success
        }
        // Aléatoire et répétition (Siri, montre, CarPlay, Centre de contrôle quand iOS les montre).
        center.changeShuffleModeCommand.isEnabled = true
        center.changeShuffleModeCommand.addTarget { [weak self] event in
            guard let self = self, let event = event as? MPChangeShuffleModeCommandEvent else { return .commandFailed }
            let wanted = event.shuffleType != .off
            if wanted != self.shuffle { self.toggleShuffle() }
            self.updateRemoteState()
            return .success
        }
        center.changeRepeatModeCommand.isEnabled = true
        center.changeRepeatModeCommand.addTarget { [weak self] event in
            guard let self = self, let event = event as? MPChangeRepeatModeCommandEvent else { return .commandFailed }
            switch event.repeatType {
            case .one: self.repeatMode = .one
            case .all: self.repeatMode = .all
            default: self.repeatMode = .off
            }
            UserDefaults.standard.set(self.repeatMode.rawValue, forKey: "repeatMode")
            self.updateRemoteState()
            return .success
        }
        center.skipForwardCommand.isEnabled = false
        center.skipBackwardCommand.isEnabled = false
    }

    /// État affiché par iOS pour Favori, Aléatoire et Répéter.
    func updateRemoteState() {
        let center = MPRemoteCommandCenter.shared()
        let favorite = current.map { LibraryStore.shared.isFavorite($0) } ?? false
        let changed = center.likeCommand.isActive != favorite
        center.likeCommand.isActive = favorite
        center.likeCommand.localizedTitle = favorite ? L("Retirer des favoris") : L("Favori")
        center.changeShuffleModeCommand.currentShuffleType = shuffle ? .items : .off
        switch repeatMode {
        case .off: center.changeRepeatModeCommand.currentRepeatType = .off
        case .all: center.changeRepeatModeCommand.currentRepeatType = .all
        case .one: center.changeRepeatModeCommand.currentRepeatType = .one
        }
        // L'étoile de l'écran verrouillé ne se redessine que si les informations de lecture sont renvoyées.
        if changed, let info = MPNowPlayingInfoCenter.default().nowPlayingInfo {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        }
    }

    private func updateNowPlaying() {
        guard let song = current else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            MPNowPlayingInfoCenter.default().playbackState = .stopped
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.title,
            MPMediaItemPropertyArtist: song.displayArtist,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: isPlaying ? position() : pausedTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(rate) : 0.0,
        ]
        if let album = song.album { info[MPMediaItemPropertyAlbumTitle] = album }
        if duration > 0 { info[MPMediaItemPropertyPlaybackDuration] = duration }
        if let artwork = artwork, artworkKey == song.id { info[MPMediaItemPropertyArtwork] = artwork }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        // État explicite : sans lui iOS le devine d'après l'activité audio et l'icône lecture/pause
        // des commandes (écran verrouillé, Centre de contrôle) peut osciller.
        MPNowPlayingInfoCenter.default().playbackState = isPlaying ? .playing : .paused
        updateRemoteState()
    }

    func refreshArtwork() {
        artworkKey = nil
        if let song = current { loadArtwork(for: song) }
    }

    /// Pochette dessinée pour les morceaux qui n'en ont pas (écran verrouillé, CarPlay).
    private static func placeholderArtwork(for seed: String) -> UIImage? {
        let side: CGFloat = 600
        let colors = artworkColors(seed).map { UIColor($0).cgColor }
        let format = UIGraphicsImageRendererFormat.default()
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
        return renderer.image { context in
            let space = CGColorSpaceCreateDeviceRGB()
            if colors.count >= 2,
               let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: [0, 1]) {
                context.cgContext.drawLinearGradient(gradient, start: .zero,
                                                     end: CGPoint(x: side, y: side), options: [])
            } else {
                UIColor.darkGray.setFill()
                context.fill(CGRect(x: 0, y: 0, width: side, height: side))
            }
            let note = UIImage(systemName: "music.note")?
                .withConfiguration(UIImage.SymbolConfiguration(pointSize: side * 0.34, weight: .semibold))
                .withTintColor(UIColor.white.withAlphaComponent(0.9), renderingMode: .alwaysOriginal)
            if let note = note {
                let box = CGRect(x: (side - note.size.width) / 2, y: (side - note.size.height) / 2,
                                 width: note.size.width, height: note.size.height)
                note.draw(in: box)
            }
        }
    }

    private func loadArtwork(for song: Song) {
        guard artworkKey != song.id else { return }
        artwork = nil
        guard let url = LibraryStore.shared.artworkURL(song) else {
            // Morceau sans pochette : on en dessine une (dégradé et note), sinon l'écran
            // verrouillé reste vide. Même dégradé que dans l'app, pour s'y retrouver.
            artworkKey = song.id
            if let drawn = AudioEngine.placeholderArtwork(for: song.id) {
                artwork = MPMediaItemArtwork(boundsSize: drawn.size) { _ in drawn }
                updateNowPlaying()
            }
            return
        }
        ImageCache.shared.load(url) { [weak self] image in
            guard let self = self, let image = image, self.current?.id == song.id else { return }
            self.artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
            self.artworkKey = song.id
            self.updateNowPlaying()
        }
    }
}

/// Analyse du son (FFT) pour le visualiseur : renvoie des bandes 0…1, espacées comme l'oreille.
final class SpectrumAnalyzer {
    private let size = 1024
    private let log2n = vDSP_Length(10)
    private let setup: FFTSetup?
    private var window: [Float]
    private let bandCount: Int
    private var peak: Float = 0.001
    private let lock = NSLock()

    init(bands: Int) {
        bandCount = bands
        setup = vDSP_create_fftsetup(vDSP_Length(10), FFTRadix(kFFTRadix2))
        window = [Float](repeating: 0, count: 1024)
        vDSP_hann_window(&window, vDSP_Length(1024), Int32(vDSP_HANN_NORM))
    }

    deinit {
        if let setup = setup { vDSP_destroy_fftsetup(setup) }
    }

    func analyze(_ buffer: AVAudioPCMBuffer) -> [Float] {
        lock.lock()
        defer { lock.unlock() }
        guard let setup = setup, let channels = buffer.floatChannelData, Int(buffer.frameLength) >= size else {
            return []
        }
        let half = size / 2
        var samples = [Float](repeating: 0, count: size)
        vDSP_vmul(channels[0], 1, window, 1, &samples, 1, vDSP_Length(size))
        var real = [Float](repeating: 0, count: half)
        var imaginary = [Float](repeating: 0, count: half)
        var magnitudes = [Float](repeating: 0, count: half)
        real.withUnsafeMutableBufferPointer { realPointer in
            imaginary.withUnsafeMutableBufferPointer { imaginaryPointer in
                guard let realBase = realPointer.baseAddress, let imaginaryBase = imaginaryPointer.baseAddress else { return }
                var split = DSPSplitComplex(realp: realBase, imagp: imaginaryBase)
                samples.withUnsafeBytes { raw in
                    guard let complex = raw.baseAddress?.assumingMemoryBound(to: DSPComplex.self) else { return }
                    vDSP_ctoz(complex, 2, &split, 1, vDSP_Length(half))
                }
                vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvmags(&split, 1, &magnitudes, 1, vDSP_Length(half))
            }
        }
        var bands = [Float](repeating: 0, count: bandCount)
        let maxBin = Float(half - 1)
        for band in 0..<bandCount {
            let low = Int(pow(maxBin, Float(band) / Float(bandCount)))
            let high = max(low + 1, Int(pow(maxBin, Float(band + 1) / Float(bandCount))))
            var sum: Float = 0
            for bin in max(1, low)..<min(half, high + 1) {
                sum += magnitudes[bin]
            }
            let count = Float(max(1, min(half, high + 1) - max(1, low)))
            bands[band] = sqrt(sum / count)
        }
        let loudest = bands.max() ?? 0
        peak = max(peak * 0.995, loudest, 0.001)
        return bands.map { min(1, pow($0 / peak, 0.8)) }
    }
}
