import Foundation

struct Schiff: Codable, Equatable {
    let id: Int
    let name: String
    let reg: String?
}

/// Was nach dem Koppeln dauerhaft auf dem Handy liegt (Schlüsselbund).
struct Kopplung: Codable, Equatable {
    let adresse: String
    let token: String
    var schiff: Schiff
}

struct Stand: Codable, Equatable {
    struct Korb: Codable, Equatable { let name: String?; let grund: String? }
    let schiff: Schiff
    let korb: Korb
}

struct Annahme: Codable, Equatable {
    let id: Int
    let korb: String?
    let grund: String?
    let schon_da: Bool?
}

enum DienstFehler: Error, Equatable {
    case adresse                    // Adresse unbrauchbar
    case keinNetz                   // keine Antwort
    case nichtGekoppelt             // 401: Kopplung in KAI gelöst
    case abgelehnt(String)          // KAI nimmt es so nie an (400, 403, 413)
    case spaeter(String)            // KAI antwortet, aber gerade nicht brauchbar (429, 5xx, fremde Seite)

    var text: String {
        switch self {
        case .adresse: "Die Adresse stimmt nicht. Sie beginnt mit https:// und steht in KAI beim Kopplungscode."
        case .keinNetz: "KAI ist nicht erreichbar. Bitte Netz und Adresse prüfen."
        case .nichtGekoppelt: "Die Kopplung wurde in KAI gelöst."
        case .abgelehnt(let t), .spaeter(let t): t
        }
    }
}

/// Die drei Wege des Schiffshandys: koppeln · stand · foto.
struct Dienst {
    var version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    var sitzung: URLSession = {
        let k = URLSessionConfiguration.ephemeral
        k.timeoutIntervalForRequest = 45
        k.waitsForConnectivity = false
        k.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: k)
    }()

    /// „kai.beispiel.de/“ → „https://kai.beispiel.de“. http nur zum eigenen Rechner (Prüfserver).
    static func adresse(_ eingabe: String) -> String? {
        var t = eingabe.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.contains("://") { t = "https://" + t }
        guard let u = URLComponents(string: t), let host = u.host?.lowercased(), !host.isEmpty, u.user == nil, u.query == nil, u.fragment == nil else { return nil }
        let lokal = host == "localhost" || host == "127.0.0.1"
        guard u.scheme?.lowercased() == "https" || (u.scheme?.lowercased() == "http" && lokal), lokal || host.contains(".") else { return nil }
        var pfad = u.path
        while pfad.hasSuffix("/") { pfad.removeLast() }
        return "\(u.scheme!.lowercased())://\(host)\(u.port.map { ":\($0)" } ?? "")\(pfad)"
    }

    /// Code so, wie KAI ihn zeigt: XXXX-XXXX.
    static func code(_ eingabe: String) -> String {
        let z = String(eingabe.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.prefix(8))
        return z.count > 4 ? "\(z.prefix(4))-\(z.dropFirst(4))" : z
    }

    func koppeln(adresse: String, code: String) async throws -> Kopplung {
        guard let basis = Dienst.adresse(adresse) else { throw DienstFehler.adresse }
        struct Antwort: Codable { let token: String; let schiff: Schiff }
        let a: Antwort = try await frage(basis, "koppeln", koerper: ["code": Dienst.code(code), "version": version])
        return Kopplung(adresse: basis, token: a.token, schiff: a.schiff)
    }

    func stand(_ k: Kopplung) async throws -> Stand { try await frage(k.adresse, "stand", token: k.token) }

    func senden(_ f: Foto, bild: Data, _ k: Kopplung) async throws -> Annahme {
        try await frage(k.adresse, "foto", token: k.token, koerper: [
            "ref": f.ref, "aufgenommen_at": Zeit.iso(f.aufgenommen), "notiz": f.notiz, "filename": "\(f.ref).jpg", "data": bild.base64EncodedString(),
        ])
    }

    private func frage<T: Decodable>(_ basis: String, _ weg: String, token: String? = nil, koerper: [String: String]? = nil) async throws -> T {
        guard let url = URL(string: "\(Vorfuehrung.ziel(basis))/api/edge/bordhandy/\(weg)") else { throw DienstFehler.adresse }
        var r = URLRequest(url: url)
        if let token {
            r.setValue(token, forHTTPHeaderField: "X-Bordhandy")
            r.setValue(version, forHTTPHeaderField: "X-Bordhandy-Version")
        }
        if let koerper {
            r.httpMethod = "POST"
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.httpBody = try JSONSerialization.data(withJSONObject: koerper)
        }
        let daten: Data, antwort: URLResponse
        do { (daten, antwort) = try await sitzung.data(for: r) } catch { throw DienstFehler.keinNetz }
        let status = (antwort as? HTTPURLResponse)?.statusCode ?? 0
        let meldung = (try? JSONSerialization.jsonObject(with: daten) as? [String: Any])?["error"] as? String
        switch status {
        case 200, 201:
            // Eine fremde Seite (z. B. Anmeldung eines WLAN) antwortet auch mit 200, aber nie mit unserer Antwort
            guard let a = try? JSONDecoder().decode(T.self, from: daten) else { throw DienstFehler.spaeter("Die Antwort kommt nicht von KAI. Ist das WLAN richtig angemeldet?") }
            return a
        case 401: throw meldung == nil ? DienstFehler.spaeter("KAI antwortet gerade nicht richtig (401).") : DienstFehler.nichtGekoppelt
        case 400, 403, 413: throw meldung == nil && status != 413 ? DienstFehler.spaeter("KAI antwortet gerade nicht richtig (\(status)).") : DienstFehler.abgelehnt(meldung ?? "Das Foto ist zu groß.")
        case 404: throw DienstFehler.spaeter("Unter dieser Adresse gibt es kein KAI.")
        case 429: throw DienstFehler.spaeter(meldung ?? "Zu viele Versuche. Bitte in ein paar Minuten noch einmal.")
        default: throw DienstFehler.spaeter("KAI antwortet gerade nicht richtig (\(status)).")
        }
    }
}

enum Zeit {
    static func iso(_ d: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: d)
    }
    static func voll(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.dateFormat = "dd.MM. HH:mm"
        return f.string(from: d)
    }
    /// „heute 10:42“, sonst „21.12. 10:42“
    static func kurz(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.dateFormat = Calendar.current.isDateInToday(d) ? "'heute' HH:mm" : "dd.MM. HH:mm"
        return f.string(from: d)
    }
}
