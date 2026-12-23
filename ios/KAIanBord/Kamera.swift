import SwiftUI
import AVFoundation

/// Kamera der App. Das Foto bleibt in der App, die Mediathek wird nie angefasst.
@MainActor
final class Kamera: NSObject, ObservableObject {
    enum Lage { case startet, bereit, gesperrt, keine }
    @Published private(set) var lage: Lage = .startet
    let sitzung = AVCaptureSession()
    private let ausgabe = AVCapturePhotoOutput()
    private let faden = DispatchQueue(label: "de.kaibsb.kaianbord.kamera", qos: .userInitiated)
    private var drehung: AVCaptureDevice.RotationCoordinator?
    private var fertig: CheckedContinuation<UIImage?, Never>?
    private var eingerichtet = false

    func starten() async {
        guard let geraet = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInTripleCamera, .builtInDualWideCamera, .builtInWideAngleCamera], mediaType: .video, position: .back).devices.first else { lage = .keine; return }
        guard await AVCaptureDevice.requestAccess(for: .video) else { lage = .gesperrt; return }
        if !eingerichtet {
            guard let eingang = try? AVCaptureDeviceInput(device: geraet) else { lage = .keine; return }
            sitzung.beginConfiguration()
            sitzung.sessionPreset = .photo
            if sitzung.canAddInput(eingang) { sitzung.addInput(eingang) }
            if sitzung.canAddOutput(ausgabe) { sitzung.addOutput(ausgabe) }
            sitzung.commitConfiguration()
            // Quer gehaltenes Handy → Foto trotzdem aufrecht
            drehung = AVCaptureDevice.RotationCoordinator(device: geraet, previewLayer: nil)
            eingerichtet = true
        }
        let s = sitzung
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            faden.async { if !s.isRunning { s.startRunning() }; c.resume() }
        }
        lage = .bereit
    }

    func anhalten() {
        let s = sitzung
        faden.async { if s.isRunning { s.stopRunning() } }
    }

    func ausloesen() async -> UIImage? {
        guard lage == .bereit, fertig == nil, let v = ausgabe.connection(with: .video) else { return nil }
        if let w = drehung?.videoRotationAngleForHorizonLevelCapture, v.isVideoRotationAngleSupported(w) { v.videoRotationAngle = w }
        return await withCheckedContinuation { c in
            fertig = c
            ausgabe.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
        }
    }
}

extension Kamera: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let bild = error == nil ? photo.fileDataRepresentation().flatMap { UIImage(data: $0) } : nil
        Task { @MainActor in self.fertig?.resume(returning: bild); self.fertig = nil }
    }
}

struct KameraVorschau: UIViewRepresentable {
    let sitzung: AVCaptureSession
    final class Flaeche: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var ebene: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
    func makeUIView(context: Context) -> Flaeche {
        let f = Flaeche()
        f.ebene.session = sitzung
        f.ebene.videoGravity = .resizeAspectFill
        return f
    }
    func updateUIView(_ uiView: Flaeche, context: Context) {}
}
