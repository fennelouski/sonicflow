import Foundation
import Security

/// Each paired Mac's token. It stays on this device and out of backups.
enum Keychain {
    private static let service = "com.nathanfennel.SonicFlowRemote.token"
    private static func query(_ id: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: id]
    }

    static func token(for id: String) -> String? {
        var q = query(id)
        q[kSecReturnData] = true
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    @discardableResult static func save(_ token: String, for id: String) -> Bool {
        remove(id)
        var q = query(id)
        q[kSecValueData] = Data(token.utf8)
        q[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    static func remove(_ id: String) { SecItemDelete(query(id) as CFDictionary) }
}
