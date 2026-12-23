import SwiftUI
import UIKit

/// Farben aus KAI, hell und dunkel.
enum Farbe {
    static let primaer = Color(hell: 0x1F6E5C, dunkel: 0x54BC9F)
    static let aufPrimaer = Color(hell: 0xFFFFFF, dunkel: 0x10241D)
    static let hintergrund = Color(hell: 0xF3F1EA, dunkel: 0x101613)
    static let flaeche = Color(hell: 0xFFFFFF, dunkel: 0x161D1A)
    static let rand = Color(hell: 0xDCD7C8, dunkel: 0x2B342E)
    static let randStark = Color(hell: 0xC7C0AC, dunkel: 0x3A453D)
    static let text = Color(hell: 0x17211F, dunkel: 0xECE8DC)
    static let textLeise = Color(hell: 0x57625A, dunkel: 0xAFB7AC)
    static let gelbGrund = Color(hell: 0xF1E6D2, dunkel: 0x3A2E17)
    static let gelbText = Color(hell: 0x7A5512, dunkel: 0xD6A03F)
    static let rotGrund = Color(hell: 0xF3DED7, dunkel: 0x3A211B)
    static let rotText = Color(hell: 0xA8402A, dunkel: 0xE27B62)
    static let gruenGrund = Color(hell: 0xE1EEE0, dunkel: 0x20341F)
    static let gruenText = Color(hell: 0x3F7A45, dunkel: 0x6FBB76)
    static let sucher = Color(hell: 0x0E1412, dunkel: 0x070A09)
    static let sucherLinie = Color(hell: 0x9FB8AE, dunkel: 0x7FA396)
}

extension Color {
    init(hell: UInt32, dunkel: UInt32) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dunkel) : UIColor(hex: hell) })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

struct Schild: View {
    let text: String
    let vorne: Color
    let hinten: Color
    var body: some View {
        Text(text).font(.caption.weight(.semibold)).padding(.horizontal, 9).padding(.vertical, 3)
            .foregroundStyle(vorne).background(hinten, in: Capsule())
    }
}

struct Hinweis: View {
    let symbol: String
    let text: String
    var rot = false
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
            Text(text).frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.subheadline).padding(12)
        .foregroundStyle(rot ? Farbe.rotText : Farbe.gelbText)
        .background(rot ? Farbe.rotGrund : Farbe.gelbGrund, in: RoundedRectangle(cornerRadius: 8))
    }
}

struct HauptKnopf: ButtonStyle {
    @Environment(\.isEnabled) private var an
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(Farbe.aufPrimaer)
            .background(Farbe.primaer.opacity(an ? (configuration.isPressed ? 0.75 : 1) : 0.4), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct NebenKnopf: ButtonStyle {
    var rot = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body.weight(.medium)).frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(rot ? Farbe.rotText : Farbe.text)
            .background(Farbe.flaeche.opacity(configuration.isPressed ? 0.6 : 1), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(rot ? Farbe.rotText : Farbe.randStark))
    }
}
