import Foundation
import Network

/// Kleiner HTTP-Server im Prüfprozess: gibt je Weg vor, was KAI antwortet, und merkt sich die Anfragen.
final class PruefServer: @unchecked Sendable {
    struct Anfrage { let weg: String; let kopf: [String: String]; let koerper: [String: String] }
    /// nil = Verbindung bricht ohne Antwort ab (kein Netz)
    typealias Regel = (Anfrage) -> (Int, String)?
    private let hoerer: NWListener
    private let faden = DispatchQueue(label: "pruefserver")
    private var _anfragen: [Anfrage] = []
    private var _regel: Regel = { _ in nil }
    var anfragen: [Anfrage] { faden.sync { _anfragen } }
    var regel: Regel { get { faden.sync { _regel } } set { faden.sync { _regel = newValue } } }
    var fotos: [Anfrage] { anfragen.filter { $0.weg == "foto" } }
    var adresse: String { "http://localhost:\(hoerer.port!.rawValue)" }

    init() throws {
        hoerer = try NWListener(using: .tcp, on: .any)
        let bereit = DispatchSemaphore(value: 0)
        hoerer.stateUpdateHandler = { if case .ready = $0 { bereit.signal() } }
        hoerer.newConnectionHandler = { [weak self] v in guard let self else { return }; v.start(queue: self.faden); self.lesen(v, Data()) }
        hoerer.start(queue: faden)
        guard bereit.wait(timeout: .now() + 10) == .success else { throw URLError(.cannotConnectToHost) }
    }
    func ende() { hoerer.cancel() }

    private func lesen(_ v: NWConnection, _ bisher: Data) {
        v.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] d, _, zu, f in
            guard let self else { return }
            var alles = bisher; if let d { alles.append(d) }
            if let t = alles.range(of: Data("\r\n\r\n".utf8)) {
                let zeilen = String(decoding: alles[..<t.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
                var kopf: [String: String] = [:]
                for z in zeilen.dropFirst() { if let i = z.firstIndex(of: ":") { kopf[z[..<i].lowercased()] = z[z.index(after: i)...].trimmingCharacters(in: .whitespaces) } }
                let rest = alles[t.upperBound...]
                if rest.count >= Int(kopf["content-length"] ?? "0")! {
                    let pfad = zeilen[0].split(separator: " ")[1]
                    let a = Anfrage(weg: String(pfad.split(separator: "/").last ?? ""), kopf: kopf, koerper: (try? JSONSerialization.jsonObject(with: rest) as? [String: String]) ?? [:])
                    self._anfragen.append(a)
                    guard let (status, text) = self._regel(a) else { v.cancel(); return }
                    let b = Data(text.utf8)
                    v.send(content: Data("HTTP/1.1 \(status) X\r\nContent-Type: application/json\r\nContent-Length: \(b.count)\r\nConnection: close\r\n\r\n".utf8) + b, completion: .contentProcessed { _ in v.cancel() })
                    return
                }
            }
            if zu || f != nil { v.cancel() } else { self.lesen(v, alles) }
        }
    }
}
