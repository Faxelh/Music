import AVFoundation
import CoreImage
import AVKit
import Combine
import SwiftUI
import UIKit

/// Fenêtre flottante de Music hors de l'application (image dans l'image d'iOS).
/// iOS ne laisse aucune app dessiner par-dessus les autres : la seule fenêtre flottante permise
/// est celle de l'image dans l'image. Music y affiche la pochette en cercle ;
/// la fenêtre offre lecture/pause et ±15 s, se déplace, se réduit sur le bord et se ferme.
final class FloatingPlayer: NSObject {
    static let shared = FloatingPlayer()

    static var enabled: Bool {
        UserDefaults.standard.object(forKey: "floatingWindow") as? Bool ?? true
    }

    private let displayLayer = AVSampleBufferDisplayLayer()
    private var host: UIView?
    private var controller: AVPictureInPictureController?
    private var bag = Set<AnyCancellable>()
    private var refresh: Timer?
    private var frame: CVPixelBuffer?
    private var renderedKey = ""
    /// Fin de la courte période qui suit un changement de morceau depuis la fenêtre.
    private var skipping: Date?
    /// Horloge de la fenêtre : suit la position du morceau, pour afficher la progression
    /// et un vrai bouton pause (au lieu de « En direct » et d'un bouton stop).
    private var timebase: CMTimebase?

    private var engine: AudioEngine { AudioEngine.shared }

    /// À appeler une fois l'interface affichée (il faut une fenêtre).
    func install() {
        guard controller == nil, AVPictureInPictureController.isPictureInPictureSupported() else { return }
        guard let window = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .flatMap(\.windows)
            .first(where: \.isKeyWindow) else { return }

        // Vue minuscule, placée derrière l'interface : elle porte l'image de la fenêtre flottante.
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 2, height: 2))
        view.isUserInteractionEnabled = false
        displayLayer.frame = view.bounds
        displayLayer.videoGravity = .resizeAspect
        view.layer.addSublayer(displayLayer)
        var clock: CMTimebase?
        CMTimebaseCreateWithSourceClock(allocator: kCFAllocatorDefault, sourceClock: CMClockGetHostTimeClock(), timebaseOut: &clock)
        if let clock {
            displayLayer.controlTimebase = clock
            timebase = clock
        }
        window.insertSubview(view, at: 0)
        host = view

        let source = AVPictureInPictureController.ContentSource(sampleBufferDisplayLayer: displayLayer, playbackDelegate: self)
        let pip = AVPictureInPictureController(contentSource: source)
        pip.delegate = self
        // Pas de boutons « 10 s » : iOS ne permet pas d'en changer l'icône. La fenêtre garde
        // seulement Lecture/Pause, fermer et agrandir ; Retour et Suivant sont sur l'écran verrouillé.
        pip.requiresLinearPlayback = true
        pip.canStartPictureInPictureAutomaticallyFromInline = Self.enabled
        controller = pip

        engine.$isPlaying
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.update() }
            .store(in: &bag)
        engine.$index
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.update() }
            .store(in: &bag)
        engine.$queue
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.update() }
            .store(in: &bag)
        // Un saut dans le morceau (barre du lecteur, ±15 s) recale la fenêtre.
        engine.clock.$duration
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.syncClock() }
            .store(in: &bag)
        update()
    }

    /// Réglage « Fenêtre flottante » modifié.
    func applySetting() {
        controller?.canStartPictureInPictureAutomaticallyFromInline = Self.enabled && engine.isPlaying
        if !Self.enabled { stop() }
    }

    /// Ouvre la fenêtre tout de suite (depuis le lecteur).
    func start() {
        install()
        update()
        guard let controller, controller.isPictureInPicturePossible else { return }
        controller.startPictureInPicture()
    }

    func stop() {
        controller?.stopPictureInPicture()
    }

    // MARK: - Image affichée

    private func update() {
        guard controller != nil else { return }
        controller?.canStartPictureInPictureAutomaticallyFromInline = Self.enabled && engine.isPlaying
        if let song = engine.current {
            let key = song.id
            if key != renderedKey || frame == nil {
                renderedKey = key
                frame = Self.pixelBuffer(from: Self.card(for: song))
            }
        }
        syncClock()
        enqueue()
        // L'image est renvoyée régulièrement : sans nouvelle image, iOS peut l'effacer.
        refresh?.invalidate()
        refresh = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.syncClock()
            self?.enqueue()
        }
    }

    /// Recale l'horloge de la fenêtre sur la position et l'état du lecteur.
    func syncClock() {
        guard let timebase else { return }
        CMTimebaseSetTime(timebase, time: CMTime(seconds: engine.clock.currentTime, preferredTimescale: 600))
        CMTimebaseSetRate(timebase, rate: engine.isPlaying ? Double(engine.rate) : 0)
        controller?.invalidatePlaybackState()
    }

    private func enqueue() {
        guard let frame else { return }
        if displayLayer.status == .failed { displayLayer.flush() }
        var format: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: frame, formatDescriptionOut: &format)
        guard let format else { return }
        var timing = CMSampleTimingInfo(duration: .invalid,
                                        presentationTimeStamp: timebase.map { CMTimebaseGetTime($0) } ?? CMClockGetTime(CMClockGetHostTimeClock()),
                                        decodeTimeStamp: .invalid)
        var sample: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: frame,
                                                 formatDescription: format, sampleTiming: &timing, sampleBufferOut: &sample)
        guard let sample else { return }
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true),
           CFArrayGetCount(attachments) > 0 {
            let dictionary = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(dictionary,
                                 Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                                 Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        displayLayer.enqueue(sample)
    }

    private static func card(for song: Song) -> UIImage {
        let artwork = LibraryStore.shared.artworkURL(song).flatMap { UIImage(contentsOfFile: $0.path) }
        return renderCard(title: song.title, artist: song.artist ?? "", artwork: artwork, seed: song.id)
    }

    /// Carte très large (2,8 : 1) : iOS taille la fenêtre flottante d'après la forme de l'image,
    /// donc une image large donne une petite fenêtre basse, discrète, au lieu d'un gros carré.
    /// Fond : la pochette floutée et assombrie ; à gauche la pochette aux coins arrondis ;
    /// à droite le titre et l'artiste.
    private static func renderCard(title: String, artist: String, artwork: UIImage?, seed: String) -> UIImage {
        let size = CGSize(width: 840, height: 300)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let rect = CGRect(origin: .zero, size: size)
            let cg = context.cgContext
            // Fond : pochette floutée, sinon dégradé tiré du titre.
            if let artwork, let blurred = blurred(artwork, in: size) {
                blurred.draw(in: rect)
                UIColor.black.withAlphaComponent(0.55).setFill()
                context.fill(rect)
            } else {
                let colors = artworkColors(seed).map { UIColor($0).cgColor } as CFArray
                if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: nil) {
                    cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
                }
                UIColor.black.withAlphaComponent(0.35).setFill()
                context.fill(rect)
            }
            // Pochette.
            let cover = CGRect(x: 32, y: 32, width: 236, height: 236)
            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: 8), blur: 24, color: UIColor.black.withAlphaComponent(0.5).cgColor)
            UIColor(white: 0.15, alpha: 1).setFill()
            UIBezierPath(roundedRect: cover, cornerRadius: 30).fill()
            cg.restoreGState()
            cg.saveGState()
            UIBezierPath(roundedRect: cover, cornerRadius: 30).addClip()
            if let artwork {
                let scale = max(cover.width / artwork.size.width, cover.height / artwork.size.height)
                let drawn = CGSize(width: artwork.size.width * scale, height: artwork.size.height * scale)
                artwork.draw(in: CGRect(x: cover.midX - drawn.width / 2, y: cover.midY - drawn.height / 2,
                                        width: drawn.width, height: drawn.height))
            } else {
                let colors = artworkColors(seed).map { UIColor($0).cgColor } as CFArray
                if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: nil) {
                    cg.drawLinearGradient(gradient, start: cover.origin, end: CGPoint(x: cover.maxX, y: cover.maxY), options: [])
                }
                if let note = UIImage(systemName: "music.note")?
                    .withConfiguration(UIImage.SymbolConfiguration(pointSize: 90, weight: .semibold))
                    .withTintColor(.white, renderingMode: .alwaysOriginal) {
                    note.draw(in: CGRect(x: cover.midX - note.size.width / 2, y: cover.midY - note.size.height / 2,
                                         width: note.size.width, height: note.size.height))
                }
            }
            cg.restoreGState()
            // Titre et artiste.
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineBreakMode = .byTruncatingTail
            paragraph.lineSpacing = 2
            let left: CGFloat = 300
            let width = size.width - left - 36
            let heading = NSAttributedString(string: title, attributes: [
                .font: UIFont.systemFont(ofSize: 44, weight: .heavy),
                .foregroundColor: UIColor.white,
                .paragraphStyle: paragraph,
            ])
            let byline = NSAttributedString(string: artist, attributes: [
                .font: UIFont.systemFont(ofSize: 32, weight: .semibold),
                .foregroundColor: UIColor.white.withAlphaComponent(0.72),
                .paragraphStyle: paragraph,
            ])
            let headingBox = heading.boundingRect(with: CGSize(width: width, height: 112),
                                                  options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
            let headingHeight = min(112, ceil(headingBox.height))
            let block = headingHeight + (artist.isEmpty ? 0 : 52)
            var y = (size.height - block) / 2
            heading.draw(with: CGRect(x: left, y: y, width: width, height: headingHeight),
                         options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
            y += headingHeight + 10
            if !artist.isEmpty {
                byline.draw(with: CGRect(x: left, y: y, width: width, height: 42),
                            options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
            }
        }
    }

    private static func blurred(_ image: UIImage, in size: CGSize) -> UIImage? {
        guard let input = CIImage(image: image) else { return nil }
        let scale = max(size.width / input.extent.width, size.height / input.extent.height)
        let scaled = input.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let output = scaled.clampedToExtent().applyingGaussianBlur(sigma: 28)
            .cropped(to: CGRect(x: (scaled.extent.width - size.width) / 2, y: (scaled.extent.height - size.height) / 2,
                                width: size.width, height: size.height))
        guard let cgImage = CIContext(options: nil).createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    private static func pixelBuffer(from image: UIImage) -> CVPixelBuffer? {
        guard let cgImage = image.cgImage else { return nil }
        let width = cgImage.width, height = cgImage.height
        let attributes: [String: Any] = [
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:],
        ]
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, attributes as CFDictionary, &buffer)
        guard let buffer else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        return buffer
    }
}

// MARK: - Commandes de la fenêtre flottante

extension FloatingPlayer: AVPictureInPictureSampleBufferPlaybackDelegate {
    func pictureInPictureController(_ controller: AVPictureInPictureController, setPlaying playing: Bool) {
        DispatchQueue.main.async {
            // Juste après un changement de morceau, iOS envoie parfois « pause » pendant que le
            // morceau suivant se charge : on l'ignore, sinon la musique s'arrêtait toute seule.
            if !playing, let until = self.skipping, Date() < until { self.syncClock(); return }
            if playing { self.engine.resume() } else { self.engine.pause() }
            self.syncClock()
        }
    }

    func pictureInPictureControllerTimeRangeForPlayback(_ controller: AVPictureInPictureController) -> CMTimeRange {
        // Durée réelle du morceau : la fenêtre montre la progression et un bouton pause.
        let duration = engine.clock.duration
        guard duration > 0 else { return CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity) }
        return CMTimeRange(start: .zero, duration: CMTime(seconds: duration, preferredTimescale: 600))
    }

    func pictureInPictureControllerIsPlaybackPaused(_ controller: AVPictureInPictureController) -> Bool {
        // Pendant un changement de morceau, la fenêtre reste sur « lecture ».
        if let until = skipping, Date() < until { return false }
        return !engine.isPlaying
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController, didTransitionToRenderSize newRenderSize: CMVideoDimensions) {}

    func pictureInPictureController(_ controller: AVPictureInPictureController, skipByInterval skipInterval: CMTime,
                                    completion completionHandler: @escaping () -> Void) {
        // iOS dessine toujours « -10 s / +10 s » dans la fenêtre flottante et ne permet pas
        // d'autres icônes. Pour de la musique, ces deux boutons servent donc à changer de
        // morceau : avancer = morceau suivant, reculer = morceau précédent.
        DispatchQueue.main.async {
            let wasPlaying = self.engine.isPlaying
            self.skipping = Date().addingTimeInterval(1.5)
            if skipInterval.seconds >= 0 { self.engine.next() } else { self.engine.previous() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                // La lecture continue sur le nouveau morceau si elle était en cours.
                if wasPlaying && !self.engine.isPlaying { self.engine.resume() }
                self.syncClock()
                completionHandler()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                if wasPlaying && !self.engine.isPlaying { self.engine.resume() }
                self.syncClock()
            }
        }
    }
}

extension FloatingPlayer: AVPictureInPictureControllerDelegate {
    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void) {
        // Toucher « agrandir » : Music revient au premier plan sur le lecteur.
        DispatchQueue.main.async {
            AppState.shared.playerOpen = true
            completionHandler(true)
        }
    }
}
