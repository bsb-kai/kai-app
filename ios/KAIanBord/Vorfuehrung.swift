import UIKit

/// Vorführung im Simulator (Startargument `-vorfuehrung`): statt der Kamera gezeichnete Bilder. Alles andere — Koppeln, Senden,
/// Warteschlange — ist die echte App gegen den Prüfserver (`ios/werkzeuge/pruefserver.py`).
enum Vorfuehrung {
    static let an = CommandLine.arguments.contains("-vorfuehrung")
    /// In der Vorführung führt die Beispieladresse zum Prüfserver auf demselben Rechner, sonst bleibt jede Adresse, wie sie ist.
    static func ziel(_ basis: String) -> String { an && basis == "https://kai.beispiel.de" ? "http://localhost:8765" : basis }
    private static var nummer = 0
    static func weiter() { nummer += 1 }

    static func bild() -> UIImage {
        let g = CGSize(width: 1200, height: 1600)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: g, format: format).image { k in
            let c = k.cgContext
            if nummer % 2 == 0 { reling(c, g) } else { tuer(c, g) }
        }
    }

    private static func verlauf(_ c: CGContext, _ r: CGRect, _ oben: UInt32, _ unten: UInt32) {
        let v = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(hex: oben).cgColor, UIColor(hex: unten).cgColor] as CFArray, locations: [0, 1])!
        c.saveGState(); c.clip(to: r)
        c.drawLinearGradient(v, start: CGPoint(x: r.midX, y: r.minY), end: CGPoint(x: r.midX, y: r.maxY), options: [])
        c.restoreGState()
    }
    private static func kasten(_ r: CGRect, _ f: UInt32, _ rund: CGFloat = 0) { UIColor(hex: f).setFill(); UIBezierPath(roundedRect: r, cornerRadius: rund).fill() }
    private static func strich(_ a: CGPoint, _ b: CGPoint, _ f: UInt32, _ w: CGFloat) {
        let p = UIBezierPath(); p.move(to: a); p.addLine(to: b); p.lineWidth = w; p.lineCapStyle = .round; UIColor(hex: f).setStroke(); p.stroke()
    }

    /// See, Ufer und eine Reling mit einem schiefen Pfosten
    private static func reling(_ c: CGContext, _ g: CGSize) {
        verlauf(c, CGRect(x: 0, y: 0, width: g.width, height: 620), 0x8FB9D6, 0xDDEAF0)
        let berge = UIBezierPath(); berge.move(to: CGPoint(x: 0, y: 620))
        for (x, y) in [(0, 520), (180, 440), (330, 510), (520, 400), (700, 500), (880, 430), (1040, 510), (1200, 460), (1200, 620)] { berge.addLine(to: CGPoint(x: x, y: y)) }
        berge.close(); UIColor(hex: 0x7F9AA6).setFill(); berge.fill()
        verlauf(c, CGRect(x: 0, y: 610, width: g.width, height: 640), 0x5E93A8, 0x2C5C70)
        for i in 0..<26 { let y = 640 + CGFloat(i) * 23, x = CGFloat((i * 311) % 1000); strich(CGPoint(x: x, y: y), CGPoint(x: x + 60 + CGFloat(i) * 5, y: y), 0x9CC3D0, 4) }
        verlauf(c, CGRect(x: 0, y: 1230, width: g.width, height: 370), 0xB98F5E, 0x8E683E)
        for i in 0..<9 { strich(CGPoint(x: 600 + CGFloat(i - 4) * 110, y: 1230), CGPoint(x: 600 + CGFloat(i - 4) * 210, y: 1600), 0x76552F, 5) }
        for (y, w) in [(960, 14), (1080, 14)] { strich(CGPoint(x: -20, y: CGFloat(y)), CGPoint(x: 1220, y: CGFloat(y) - 16), 0xC9D2D3, CGFloat(w)) }
        for (x, s) in [(130, 0), (450, 0), (770, 58), (1090, 0)] {
            strich(CGPoint(x: x + s, y: 830), CGPoint(x: x, y: 1236), 0xE9EEEE, 30)
            kasten(CGRect(x: x - 48, y: 1228, width: 96, height: 26), 0xAEB9BB, 8)
        }
        strich(CGPoint(x: -20, y: 830), CGPoint(x: 800, y: 822), 0xF4F7F7, 42)
        strich(CGPoint(x: 846, y: 858), CGPoint(x: 1220, y: 812), 0xF4F7F7, 42)
    }

    /// Salontür, die einen Spalt offen steht
    private static func tuer(_ c: CGContext, _ g: CGSize) {
        verlauf(c, CGRect(origin: .zero, size: g), 0xEDE6D8, 0xCFC4AE)
        kasten(CGRect(x: 0, y: 1360, width: g.width, height: 240), 0x7D6A52)
        kasten(CGRect(x: 290, y: 190, width: 650, height: 1190), 0x5E4A33, 14)
        kasten(CGRect(x: 330, y: 230, width: 570, height: 1140), 0x2A211A)
        kasten(CGRect(x: 330, y: 230, width: 520, height: 1140), 0x9A7448, 6)
        kasten(CGRect(x: 400, y: 310, width: 380, height: 430), 0xBFD6DC, 10)
        strich(CGPoint(x: 440, y: 690), CGPoint(x: 700, y: 360), 0xDCEAED, 16)
        kasten(CGRect(x: 400, y: 850, width: 380, height: 420), 0x8B673E, 10)
        kasten(CGRect(x: 775, y: 790, width: 34, height: 120), 0xD9D2C2, 14)
        let t = "SALON" as NSString
        t.draw(at: CGPoint(x: 520, y: 765), withAttributes: [.font: UIFont.systemFont(ofSize: 46, weight: .semibold), .foregroundColor: UIColor(hex: 0x3B2C1B)])
    }
}
