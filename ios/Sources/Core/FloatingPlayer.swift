import AVFoundation
import AVKit
import Combine
import UIKit

/// Fenêtre flottante de Music hors de l'application (image dans l'image d'iOS).
/// iOS ne laisse aucune app dessiner par-dessus les autres : la seule fenêtre flottante permise
/// est celle de l'image dans l'image. Music y affiche la pochette, le titre et l'artiste ;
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
        window.insertSubview(view, at: 0)
        host = view

        let source = AVPictureInPictureController.ContentSource(sampleBufferDisplayLayer: displayLayer, playbackDelegate: self)
        let pip = AVPictureInPictureController(contentSource: source)
        pip.delegate = self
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
        update()
    }

    /// Réglage « Fenêtre flottante » modifié.
    func applySetting() {
        controller?.canStartPictureInPictureAutomaticallyFromInline = Self.enabled && engine.current != nil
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
        controller?.canStartPictureInPictureAutomaticallyFromInline = Self.enabled && engine.current != nil
        if let song = engine.current {
            let key = song.id
            if key != renderedKey || frame == nil {
                renderedKey = key
                frame = Self.pixelBuffer(from: Self.card(for: song))
            }
        }
        enqueue()
        controller?.invalidatePlaybackState()
        // L'image est renvoyée régulièrement : sans nouvelle image, iOS peut l'effacer.
        refresh?.invalidate()
        refresh = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.enqueue() }
    }

    private func enqueue() {
        guard let frame else { return }
        if displayLayer.status == .failed { displayLayer.flush() }
        var format: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: frame, formatDescriptionOut: &format)
        guard let format else { return }
        var timing = CMSampleTimingInfo(duration: .invalid,
                                        presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()),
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

    /// Carte 16:9 : pochette à gauche, titre et artiste à droite.
    private static func card(for song: Song) -> UIImage {
        let size = CGSize(width: 640, height: 360)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let artwork = LibraryStore.shared.artworkURL(song).flatMap { UIImage(contentsOfFile: $0.path) }
            let rect = CGRect(origin: .zero, size: size)
            // Fond : la pochette floutée et assombrie, sinon un dégradé.
            if let artwork {
                artwork.draw(in: rect.insetBy(dx: -80, dy: -200), blendMode: .normal, alpha: 1)
                UIColor.black.withAlphaComponent(0.62).setFill()
                context.fill(rect)
            } else {
                let colors = [UIColor(red: 0.95, green: 0.2, blue: 0.45, alpha: 1).cgColor,
                              UIColor(red: 0.35, green: 0.2, blue: 0.85, alpha: 1).cgColor] as CFArray
                if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                    context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
                }
            }
            let cover = CGRect(x: 30, y: 40, width: 280, height: 280)
            let path = UIBezierPath(roundedRect: cover, cornerRadius: 26)
            context.cgContext.saveGState()
            path.addClip()
            if let artwork {
                artwork.draw(in: cover)
            } else {
                UIColor.white.withAlphaComponent(0.15).setFill()
                context.fill(cover)
                let note = UIImage(systemName: "music.note")?.withTintColor(.white, renderingMode: .alwaysOriginal)
                note?.draw(in: cover.insetBy(dx: 80, dy: 80))
            }
            context.cgContext.restoreGState()

            let paragraph = NSMutableParagraphStyle()
            paragraph.lineBreakMode = .byTruncatingTail
            let title = NSAttributedString(string: song.title, attributes: [
                .font: UIFont.systemFont(ofSize: 34, weight: .bold),
                .foregroundColor: UIColor.white,
                .paragraphStyle: paragraph,
            ])
            let artist = NSAttributedString(string: song.artist ?? "", attributes: [
                .font: UIFont.systemFont(ofSize: 26, weight: .medium),
                .foregroundColor: UIColor.white.withAlphaComponent(0.75),
                .paragraphStyle: paragraph,
            ])
            title.draw(with: CGRect(x: 336, y: 110, width: 280, height: 90), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
            artist.draw(with: CGRect(x: 336, y: 210, width: 280, height: 40), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
        }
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
            if playing { self.engine.resume() } else { self.engine.pause() }
            controller.invalidatePlaybackState()
        }
    }

    func pictureInPictureControllerTimeRangeForPlayback(_ controller: AVPictureInPictureController) -> CMTimeRange {
        // Pas de barre de progression : la fenêtre se comporte comme un direct (lecture/pause seulement).
        CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity)
    }

    func pictureInPictureControllerIsPlaybackPaused(_ controller: AVPictureInPictureController) -> Bool {
        !engine.isPlaying
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController, didTransitionToRenderSize newRenderSize: CMVideoDimensions) {}

    func pictureInPictureController(_ controller: AVPictureInPictureController, skipByInterval skipInterval: CMTime,
                                    completion completionHandler: @escaping () -> Void) {
        DispatchQueue.main.async {
            let target = max(0, self.engine.clock.currentTime + skipInterval.seconds)
            self.engine.seek(to: target)
            completionHandler()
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
