import Foundation
import UIKit

/// Ein aufgenommenes Foto auf dem Handy. `ref` bleibt bei jedem Sendeversuch gleich — KAI nimmt es damit nur einmal an.
struct Foto: Codable, Equatable, Identifiable {
    enum Status: String, Codable { case wartet, gesendet, abgelehnt }
    let ref: String
    let aufgenommen: Date
    var notiz: String
    let schiffId: Int
    let schiffName: String
    var status: Status = .wartet
    var gesendetAt: Date?
    var nachgesendet = false
    var korb: String?
    var grund: String?
    var id: String { ref }
}

/// Fotos dauerhaft im App-Ordner (überstehen Neustart und Update): je Foto `<ref>.json`, `<ref>.klein.jpg` und bis zur Annahme `<ref>.jpg`.
/// Reihenfolge beim Speichern: erst das Bild, dann der Eintrag — so gibt es nie einen Eintrag ohne Bild.
final class Ablage {
    let ordner: URL
    static let behalten = 20        // so viele erledigte Fotos bleiben in der Liste

    init(ordner: URL? = nil) {
        self.ordner = ordner ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Fotos", isDirectory: true)
        try? FileManager.default.createDirectory(at: self.ordner, withIntermediateDirectories: true)
    }

    private func pfad(_ ref: String, _ endung: String) -> URL { ordner.appendingPathComponent("\(ref).\(endung)") }
    private let schutz: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]

    func anlegen(_ f: Foto, bild: Data) throws {
        try bild.write(to: pfad(f.ref, "jpg"), options: schutz)
        if let klein = Bild.jpeg(bild, kante: 480, guete: 0.7) { try? klein.write(to: pfad(f.ref, "klein.jpg"), options: schutz) }
        try sichern(f)
    }

    func sichern(_ f: Foto) throws {
        try JSONEncoder().encode(f).write(to: pfad(f.ref, "json"), options: schutz)
        if f.status == .gesendet { try? FileManager.default.removeItem(at: pfad(f.ref, "jpg")) }
    }

    /// Neueste zuerst.
    func alle() -> [Foto] {
        let d = (try? FileManager.default.contentsOfDirectory(at: ordner, includingPropertiesForKeys: nil)) ?? []
        return d.filter { $0.pathExtension == "json" }
            .compactMap { (try? Data(contentsOf: $0)).flatMap { try? JSONDecoder().decode(Foto.self, from: $0) } }
            .sorted { $0.aufgenommen > $1.aufgenommen }
    }

    func bild(_ f: Foto) -> Data? { try? Data(contentsOf: pfad(f.ref, "jpg")) }
    func klein(_ f: Foto) -> UIImage? { UIImage(contentsOfFile: pfad(f.ref, "klein.jpg").path) }

    func entfernen(_ f: Foto) {
        for e in ["json", "jpg", "klein.jpg"] { try? FileManager.default.removeItem(at: pfad(f.ref, e)) }
    }

    /// Nur Angenommenes wird aufgeräumt; was wartet oder abgelehnt ist, bleibt immer liegen.
    func aufraeumen() {
        for f in alle().filter({ $0.status == .gesendet }).dropFirst(Ablage.behalten) { entfernen(f) }
    }
}

enum Bild {
    /// Verkleinern (lange Kante), aufrecht, ohne Zusatzdaten wie den Aufnahmeort.
    static func jpeg(_ bild: UIImage, kante: CGFloat, guete: CGFloat) -> Data? {
        let px = CGSize(width: bild.size.width * bild.scale, height: bild.size.height * bild.scale)
        guard px.width > 0, px.height > 0 else { return nil }
        let f = min(1, kante / max(px.width, px.height))
        let ziel = CGSize(width: (px.width * f).rounded(), height: (px.height * f).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: ziel, format: format).jpegData(withCompressionQuality: guete) { _ in bild.draw(in: CGRect(origin: .zero, size: ziel)) }
    }
    static func jpeg(_ d: Data, kante: CGFloat, guete: CGFloat) -> Data? { UIImage(data: d).flatMap { jpeg($0, kante: kante, guete: guete) } }
}
