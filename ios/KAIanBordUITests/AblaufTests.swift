import XCTest

/// Der ganze Ablauf in der echten App gegen den Prüfserver (`werkzeuge/pruefserver.py`), mit Bildschirmfotos nach `BILDER`.
/// Hell und dunkel: der Lauf wird je Darstellung einmal gestartet (`ZUSATZ` = Endung der Dateinamen, `RUHE` = Sekunden je Schirm fürs Video).
@MainActor
final class AblaufTests: XCTestCase {
    private let app = XCUIApplication()
    private var umgebung: [String: String] { ProcessInfo.processInfo.environment }

    private func steuer(_ q: String) async throws {
        let (_, a) = try await URLSession.shared.data(from: URL(string: "http://localhost:8765/steuer?\(q)")!)
        XCTAssertEqual((a as? HTTPURLResponse)?.statusCode, 200)
    }
    private func foto(_ name: String) {
        Thread.sleep(forTimeInterval: Double(umgebung["RUHE"] ?? "") ?? 0.8)
        guard let ordner = umgebung["BILDER"], !ordner.isEmpty else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(ordner)/\(name)\(umgebung["ZUSATZ"] ?? "").png"))
    }
    private func da(_ e: XCUIElement, _ s: TimeInterval = 15, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(e.waitForExistence(timeout: s), "fehlt: \(e)", file: file, line: line)
    }
    private func text(_ t: String) -> XCUIElement { app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", t)).firstMatch }

    func testAblauf() async throws {
        continueAfterFailure = false
        try await steuer("netz=an&geloest=nein")
        app.launchArguments = ["-vorfuehrung", "-zuruecksetzen", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()

        // Koppeln: erst falscher, dann richtiger Code
        let adresse = app.textFields["adresse"]
        da(adresse); foto("01-koppeln")
        adresse.tap(); adresse.typeText("https://kai.beispiel.de")
        let code = app.textFields["code"]
        code.tap(); code.typeText("abcd9999")
        XCTAssertEqual(code.value as? String, "ABCD-9999")
        code.typeText("\n")
        da(text("Code ungültig oder abgelaufen")); foto("02-koppeln-falscher-code")
        code.tap(); code.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 9) + "abcd2345")
        foto("03-koppeln-ausgefuellt")
        code.typeText("\n")
        da(app.buttons["foto"]); da(text("an Bord: M. Muster")); foto("04-start-leer")

        // Foto mit Notiz, sofort gesendet
        app.buttons["foto"].tap()
        da(app.buttons["ausloesen"]); foto("05-aufnahme")
        app.buttons["ausloesen"].tap()
        da(app.buttons["senden"]); foto("06-foto-senden")
        notiz("Reling am Oberdeck locker"); foto("07-notiz")
        app.buttons["Fertig"].firstMatch.tap(); foto("08-notiz-fertig")
        app.buttons["senden"].tap()
        da(app.staticTexts["Gesendet"]); foto("09-gesendet")

        // Ohne Netz: zwei Fotos warten, auch nach einem Neustart der App
        try await steuer("netz=aus")
        app.buttons["noch"].tap(); da(app.buttons["ausloesen"]); app.buttons["ausloesen"].tap()
        da(app.buttons["senden"]); notiz("Salontür schließt nicht"); app.buttons["Fertig"].firstMatch.tap()
        app.buttons["senden"].tap()
        da(app.staticTexts["Gespeichert"]); foto("10-gespeichert-ohne-netz")
        app.buttons["noch"].tap(); da(app.buttons["ausloesen"]); app.buttons["ausloesen"].tap()
        da(app.buttons["senden"]); app.buttons["senden"].tap()
        da(app.staticTexts["Gespeichert"]); app.buttons["fertig"].tap()
        da(text("2 Fotos warten")); foto("11-start-ohne-netz")
        app.terminate()
        app.launchArguments.removeAll { $0 == "-zuruecksetzen" }
        app.launch()
        da(text("2 Fotos warten"))

        // Netz wieder da: geht von selbst hinaus
        try await steuer("netz=an")
        da(text("2 Fotos nachgesendet"), 40); foto("12-nachgesendet")
        XCTAssertFalse(text("2 Fotos warten").exists)
        text("Salontür schließt nicht").tap()
        da(app.buttons["Schließen"]); foto("13-foto-einzeln")
        app.buttons["Schließen"].tap()
        da(app.buttons["handy"]); app.buttons["handy"].tap()
        da(app.buttons["neukoppeln"]); foto("14-dieses-handy")

        // Kopplung in KAI gelöst
        try await steuer("geloest=ja")
        da(app.staticTexts["Kopplung gelöst"], 40); foto("15-kopplung-geloest")
        try await steuer("geloest=nein")
    }

    private func notiz(_ t: String) {
        let feld = app.descendants(matching: .any)["notiz"].firstMatch
        da(feld); feld.tap(); feld.typeText(t)
    }
}
