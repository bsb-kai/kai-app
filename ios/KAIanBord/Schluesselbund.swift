import Foundation
import Security

/// Kopplung im Schlüsselbund: nur auf diesem Gerät, lesbar nach dem ersten Entsperren.
struct Schluesselbund {
    var dienst = "de.kaibsb.kaianbord.kopplung"

    private var suche: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: dienst, kSecAttrAccount as String: "handy"]
    }

    func lesen() -> Kopplung? {
        var frage = suche
        frage[kSecReturnData as String] = true
        frage[kSecMatchLimit as String] = kSecMatchLimitOne
        var treffer: CFTypeRef?
        guard SecItemCopyMatching(frage as CFDictionary, &treffer) == errSecSuccess, let d = treffer as? Data else { return nil }
        return try? JSONDecoder().decode(Kopplung.self, from: d)
    }

    @discardableResult
    func speichern(_ k: Kopplung) -> Bool {
        guard let d = try? JSONEncoder().encode(k) else { return false }
        SecItemDelete(suche as CFDictionary)
        var neu = suche
        neu[kSecValueData as String] = d
        neu[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(neu as CFDictionary, nil) == errSecSuccess
    }

    func loeschen() { SecItemDelete(suche as CFDictionary) }
}
