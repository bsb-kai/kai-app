import SwiftUI
import Network

/// Der eine Zustand der App: Kopplung, Fotos, Netz, Senden.
@MainActor
final class Zustand: ObservableObject {
    @Published private(set) var kopplung: Kopplung?
    @Published private(set) var stand: Stand?
    @Published private(set) var fotos: [Foto] = []
    @Published private(set) var geloest = false            // KAI kennt den Schlüssel nicht mehr
    @Published private(set) var ohneNetz = false
    @Published private(set) var stoerung: String?          // KAI antwortet, nimmt aber gerade nichts an
    @Published private(set) var verbundenAt: Date?
    @Published var meldung: String?                        // kurze Zeile unten („2 Fotos nachgesendet“)

    let dienst: Dienst
    let ablage: Ablage
    private let bund: Schluesselbund
    private let monitor = NWPathMonitor()
    private var sendet = false
    private var nochmal = false
    private var frisch: Set<String> = []                   // gerade aufgenommen, erster Versuch läuft

    init(dienst: Dienst = Dienst(), ablage: Ablage = Ablage(), bund: Schluesselbund = Schluesselbund(), beobachten: Bool = true) {
        self.dienst = dienst
        self.ablage = ablage
        self.bund = bund
        kopplung = bund.lesen()
        fotos = ablage.alle()
        guard beobachten else { return }
        monitor.pathUpdateHandler = { [weak self] pfad in
            let da = pfad.status == .satisfied
            Task { @MainActor in
                guard let self else { return }
                if da { await self.abgleichen() } else { self.ohneNetz = true }
            }
        }
        monitor.start(queue: DispatchQueue(label: "de.kaibsb.kaianbord.netz"))
    }

    deinit { monitor.cancel() }

    /// Fotos, die auf das Senden an das jetzige Schiff warten.
    var wartend: [Foto] { fotos.filter { $0.status == .wartet && $0.schiffId == kopplung?.schiff.id } }
    /// Fotos eines früher gekoppelten Schiffs: gehen nie an ein anderes Schiff.
    var fremd: [Foto] { fotos.filter { $0.status == .wartet && $0.schiffId != kopplung?.schiff.id } }

    /// Wer an Bord angemeldet ist — KAI nennt den Korb und den Grund dafür.
    var anBord: String {
        guard let s = stand else { return "" }
        if s.korb.grund?.contains("angemeldet") == true, s.korb.grund?.contains("niemand") != true, let n = s.korb.name { return "an Bord: \(n)" }
        return "niemand angemeldet"
    }
    var gehtAn: String {
        guard let s = stand, let n = s.korb.name else { return "Korb des Schiffsführers" }
        return n.hasPrefix("Korb") ? n : "Korb von \(n)"
    }

    func koppeln(adresse: String, code: String) async throws {
        let k = try await dienst.koppeln(adresse: adresse, code: code)
        guard bund.speichern(k) else { throw DienstFehler.spaeter("Der Schlüssel ließ sich auf dem Handy nicht speichern. Bitte in KAI einen neuen Code erzeugen.") }
        kopplung = k
        geloest = false
        stand = nil
        await abgleichen()
    }

    /// Kopplung auf diesem Handy vergessen. Wartende Fotos bleiben liegen.
    func vergessen() {
        bund.loeschen()
        kopplung = nil
        stand = nil
        geloest = false
    }

    /// Sichert das Foto dauerhaft und versucht es sofort zu senden. Rückgabe: Stand danach.
    func aufnehmen(bild: Data, notiz: String, aufgenommen: Date) async throws -> Foto {
        guard let k = kopplung else { throw DienstFehler.nichtGekoppelt }
        let f = Foto(ref: UUID().uuidString.lowercased(), aufgenommen: aufgenommen, notiz: notiz.trimmingCharacters(in: .whitespacesAndNewlines), schiffId: k.schiff.id, schiffName: k.schiff.name)
        try ablage.anlegen(f, bild: bild)
        fotos = ablage.alle()
        frisch.insert(f.ref)
        await senden()
        frisch.remove(f.ref)
        return fotos.first { $0.ref == f.ref } ?? f
    }

    func entfernen(_ f: Foto) {
        ablage.entfernen(f)
        fotos = ablage.alle()
    }

    /// Stand holen und Wartendes nachsenden (Start, Vordergrund, Netz wieder da, alle 20 s).
    func abgleichen() async {
        guard let k = kopplung, !geloest else { return }
        do {
            stand = try await dienst.stand(k)
            erreicht()
            if let s = stand?.schiff, s != k.schiff { var neu = k; neu.schiff = s; if bund.speichern(neu) { kopplung = neu } }
        } catch { fehler(error); return }
        await senden()
    }

    /// Älteste zuerst, eines nach dem anderen. Läuft schon ein Durchgang, folgt danach noch einer.
    func senden() async {
        if sendet {
            nochmal = true
            // Das eben aufgenommene Foto geht im laufenden Durchgang mit; kurz darauf warten, damit die Anzeige stimmt
            for _ in 0..<600 where sendet { try? await Task.sleep(nanoseconds: 100_000_000) }
            return
        }
        sendet = true
        defer { sendet = false }
        let hintergrund = UIApplication.shared.beginBackgroundTask(withName: "Fotos senden")
        defer { if hintergrund != .invalid { UIApplication.shared.endBackgroundTask(hintergrund) } }
        var nach = 0
        repeat {
            nochmal = false
            for f in wartend.reversed() {
                guard let k = kopplung, !geloest else { return }
                guard let bild = ablage.bild(f) else { ablehnen(f, "Die Bilddatei fehlt auf dem Handy."); continue }
                do {
                    let a = try await dienst.senden(f, bild: bild, k)
                    var g = f
                    g.status = .gesendet
                    g.gesendetAt = Date()
                    g.nachgesendet = !frisch.contains(f.ref)
                    g.korb = a.korb
                    g.grund = a.grund
                    try? ablage.sichern(g)
                    if g.nachgesendet { nach += 1 }
                    erreicht()
                    fotos = ablage.alle()
                } catch DienstFehler.abgelehnt(let t) {
                    ablehnen(f, t)
                } catch {
                    fehler(error)
                    if nach > 0 { melden(nach) }
                    return
                }
            }
        } while nochmal
        ablage.aufraeumen()
        fotos = ablage.alle()
        if nach > 0 { melden(nach) }
    }

    private func melden(_ n: Int) { meldung = "\(n) \(n == 1 ? "Foto" : "Fotos") nachgesendet · Aufnahmezeit bleibt" }

    private func ablehnen(_ f: Foto, _ grund: String) {
        var g = f
        g.status = .abgelehnt
        g.grund = grund
        try? ablage.sichern(g)
        fotos = ablage.alle()
    }

    private func erreicht() { ohneNetz = false; stoerung = nil; verbundenAt = Date() }

    private func fehler(_ e: Error) {
        switch e as? DienstFehler {
        case .nichtGekoppelt: geloest = true; ohneNetz = false; stoerung = nil
        case .keinNetz, .none: ohneNetz = true; stoerung = nil
        case .some(let d): ohneNetz = false; stoerung = d.text
        }
    }
}
