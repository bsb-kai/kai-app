import XCTest
@testable import KAIanBord

@MainActor
final class AblaufTests: XCTestCase {
    private var server: PruefServer!
    private var ordner: URL!
    private let bund = Schluesselbund(dienst: "pruefung.kopplung")
    private let schiff = #"{"id":7,"name":"MS-BEISPIEL","reg":"KN 0000"}"#
    private var bild: Data { UIGraphicsImageRenderer(size: CGSize(width: 40, height: 30)).jpegData(withCompressionQuality: 0.8) { c in UIColor.red.setFill(); c.fill(CGRect(x: 0, y: 0, width: 40, height: 30)) } }

    override func setUp() async throws {
        server = try PruefServer()
        ordner = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        bund.loeschen()
        server.regel = gut
    }
    override func tearDown() async throws { server.ende(); bund.loeschen(); try? FileManager.default.removeItem(at: ordner) }

    private var gut: PruefServer.Regel {
        let s = schiff
        return { a in
            switch a.weg {
            case "koppeln": a.koerper["code"] == "ABCD-2345" ? (200, #"{"token":"t1","schiff":\#(s)}"#) : (403, #"{"error":"Code ungültig oder abgelaufen"}"#)
            case "stand": (200, #"{"schiff":\#(s),"korb":{"name":"M. Muster","grund":"zur Aufnahmezeit laut Schiffstatus an Bord angemeldet"}}"#)
            default: (201, #"{"id":1,"korb":"M. Muster","grund":"g"}"#)
            }
        }
    }
    private func neu() -> Zustand { Zustand(ablage: Ablage(ordner: ordner), bund: bund, beobachten: false) }
    private func gekoppelt() async throws -> Zustand { let z = neu(); try await z.koppeln(adresse: server.adresse, code: "abcd2345"); return z }

    func testAdresseUndCode() {
        XCTAssertEqual(Dienst.adresse(" kai.beispiel.de/ "), "https://kai.beispiel.de")
        XCTAssertEqual(Dienst.adresse("https://KAI.beispiel.de/test/"), "https://kai.beispiel.de/test")
        for falsch in ["", "http://kai.beispiel.de", "kai", "https://a:b@kai.beispiel.de", "ftp://kai.beispiel.de"] { XCTAssertNil(Dienst.adresse(falsch), falsch) }
        XCTAssertEqual(Dienst.code("abcd 2345x"), "ABCD-2345")
        XCTAssertEqual(Dienst.code("ab"), "AB")
    }

    func testKoppelnBleibtNachNeustart() async throws {
        let z = try await gekoppelt()
        XCTAssertEqual(z.kopplung?.schiff.name, "MS-BEISPIEL")
        XCTAssertEqual(z.anBord, "an Bord: M. Muster")
        XCTAssertEqual(z.gehtAn, "Korb von M. Muster")
        XCTAssertEqual(neu().kopplung?.token, "t1", "Schlüssel liegt im Schlüsselbund")
        XCTAssertEqual(server.anfragen.first?.koerper["code"], "ABCD-2345")
    }

    func testFalscherCode() async {
        let z = neu()
        do { try await z.koppeln(adresse: server.adresse, code: "XXXX-0000"); XCTFail("hätte scheitern müssen") }
        catch { XCTAssertEqual(error as? DienstFehler, .abgelehnt("Code ungültig oder abgelaufen")) }
        XCTAssertNil(z.kopplung)
    }

    func testSofortGesendet() async throws {
        let z = try await gekoppelt()
        let zeit = Date(timeIntervalSince1970: 1_790_000_000.25)
        let f = try await z.aufnehmen(bild: bild, notiz: " Notiz ", aufgenommen: zeit)
        XCTAssertEqual(f.status, .gesendet)
        XCTAssertFalse(f.nachgesendet)
        let a = try XCTUnwrap(server.fotos.first)
        XCTAssertEqual(a.kopf["x-bordhandy"], "t1")
        XCTAssertEqual(a.koerper["ref"], f.ref)
        XCTAssertEqual(a.koerper["notiz"], "Notiz")
        XCTAssertEqual(a.koerper["aufgenommen_at"], Zeit.iso(zeit))
        XCTAssertNotNil(Data(base64Encoded: a.koerper["data"] ?? "").flatMap { UIImage(data: $0) })
        XCTAssertNil(z.ablage.bild(f), "großes Bild nach der Annahme vom Handy weg")
        XCTAssertNotNil(z.ablage.klein(f))
    }

    func testOhneNetzWartetUndGehtNachNeustartMitGleicherKennungHinaus() async throws {
        let z = try await gekoppelt()
        server.regel = { _ in nil }
        let zeit = Date(timeIntervalSinceNow: -3600)
        let a = try await z.aufnehmen(bild: bild, notiz: "eins", aufgenommen: zeit)
        let b = try await z.aufnehmen(bild: bild, notiz: "zwei", aufgenommen: zeit.addingTimeInterval(60))
        XCTAssertEqual([a.status, b.status], [.wartet, .wartet])
        XCTAssertTrue(z.ohneNetz)

        let nachher = neu()                 // App beendet und neu gestartet
        XCTAssertEqual(nachher.wartend.count, 2)
        let vorher = server.fotos.count
        server.regel = gut
        await nachher.abgleichen()
        XCTAssertFalse(nachher.ohneNetz)
        XCTAssertTrue(nachher.wartend.isEmpty)
        XCTAssertTrue(nachher.fotos.allSatisfy { $0.status == .gesendet && $0.nachgesendet })
        XCTAssertEqual(nachher.meldung, "2 Fotos nachgesendet · Aufnahmezeit bleibt")
        let gesendet = server.fotos.dropFirst(vorher)
        XCTAssertEqual(gesendet.map { $0.koerper["ref"] }, [a.ref, b.ref], "älteste zuerst, Kennung unverändert")
        XCTAssertEqual(gesendet.first?.koerper["aufgenommen_at"], Zeit.iso(zeit))
        await nachher.abgleichen()
        XCTAssertEqual(server.fotos.count, vorher + 2, "nichts doppelt")
    }

    func testAntwortGingVerloren() async throws {
        let z = try await gekoppelt()
        server.regel = { _ in nil }          // KAI hat es bekommen, die Antwort kam nie an
        let f = try await z.aufnehmen(bild: bild, notiz: "", aufgenommen: Date())
        let g = gut
        server.regel = { $0.weg == "foto" ? (200, #"{"id":1,"korb":"M. Muster","schon_da":true}"#) : g($0) }
        await z.abgleichen()
        XCTAssertEqual(z.fotos.first?.status, .gesendet)
        XCTAssertEqual(Set(server.fotos.map { $0.koerper["ref"] }), [f.ref])
    }

    func testKopplungGeloestBehaeltFotos() async throws {
        let z = try await gekoppelt()
        server.regel = { _ in (401, #"{"error":"Nicht gekoppelt"}"#) }
        _ = try await z.aufnehmen(bild: bild, notiz: "", aufgenommen: Date())
        XCTAssertTrue(z.geloest)
        XCTAssertEqual(z.wartend.count, 1)
        server.regel = gut
        try await z.koppeln(adresse: server.adresse, code: "ABCD-2345")
        XCTAssertFalse(z.geloest)
        XCTAssertTrue(z.wartend.isEmpty, "nach dem Neukoppeln mit demselben Schiff geht es hinaus")
    }

    func testAnderesSchiffBekommtDieFotosNicht() async throws {
        let z = try await gekoppelt()
        server.regel = { _ in nil }
        _ = try await z.aufnehmen(bild: bild, notiz: "", aufgenommen: Date())
        z.vergessen()
        let g = gut, anderes = #"{"id":8,"name":"MS-BEISPIEL ZWEI","reg":null}"#
        server.regel = { a in
            switch a.weg {
            case "koppeln": (200, #"{"token":"t2","schiff":\#(anderes)}"#)
            case "stand": (200, #"{"schiff":\#(anderes),"korb":{"name":"Korb des Schiffs","grund":"niemand angemeldet"}}"#)
            default: g(a)
            }
        }
        let vorher = server.fotos.count
        try await z.koppeln(adresse: server.adresse, code: "ABCD-2345")
        XCTAssertEqual(z.fremd.count, 1)
        XCTAssertEqual(server.fotos.count, vorher)
        XCTAssertEqual(z.anBord, "niemand angemeldet")
        XCTAssertEqual(z.gehtAn, "Korb des Schiffs")
    }

    func testAblehnungHaeltDieUebrigenNichtAuf() async throws {
        let z = try await gekoppelt()
        server.regel = { _ in nil }
        _ = try await z.aufnehmen(bild: bild, notiz: "schlecht", aufgenommen: Date(timeIntervalSinceNow: -60))
        _ = try await z.aufnehmen(bild: bild, notiz: "gut", aufgenommen: Date())
        let g = gut
        server.regel = { $0.koerper["notiz"] == "schlecht" ? (400, #"{"error":"Das ist kein Bild"}"#) : g($0) }
        await z.abgleichen()
        XCTAssertEqual(z.fotos.map(\.status), [.gesendet, .abgelehnt])
        XCTAssertEqual(z.fotos.last?.grund, "Das ist kein Bild")
        XCTAssertNotNil(z.ablage.bild(z.fotos.last!), "abgelehntes Foto bleibt auf dem Handy")
    }

    func testServerfehlerUndFremdeSeiteWarten() async throws {
        let z = try await gekoppelt()
        for (status, text) in [(502, "<html>"), (200, "<html>WLAN-Anmeldung</html>"), (401, "<html>"), (403, "<html>")] {
            server.regel = { _ in (status, text) }
            await z.abgleichen()
            XCTAssertNotNil(z.stoerung, "\(status)")
            XCTAssertFalse(z.geloest)
        }
        let f = try await z.aufnehmen(bild: bild, notiz: "", aufgenommen: Date())
        XCTAssertEqual(f.status, .wartet)
    }

    func testAufraeumenBehaeltWartendes() throws {
        let a = Ablage(ordner: ordner)
        for i in 0..<30 {
            var f = Foto(ref: "r\(i)", aufgenommen: Date(timeIntervalSince1970: Double(i)), notiz: "", schiffId: 7, schiffName: "MS-BEISPIEL")
            f.status = i < 3 ? .wartet : .gesendet
            try a.anlegen(f, bild: bild)
        }
        a.aufraeumen()
        XCTAssertEqual(a.alle().filter { $0.status == .gesendet }.count, Ablage.behalten)
        XCTAssertEqual(a.alle().filter { $0.status == .wartet }.count, 3)
    }
}
