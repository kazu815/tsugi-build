import CryptoKit
import Foundation
import LocalAuthentication
import Security

/// The passkeys Tsugi keeps. The key itself is made in this iPad's Secure Enclave and can't be read
/// by anyone, Tsugi included; it signs only after Face ID, Touch ID or the passcode. What stands in
/// the keychain is for this iPad alone and goes into no backup and no iCloud.
enum Keyring {
    struct Item: Codable, Identifiable, Equatable {
        /// The credential's id, as sites write it.
        var id: String
        var owner: String
        var user: Data
        var name: String
        var shown: String
        var made: Date
        /// Only the Secure Enclave that made it can do anything with this.
        var key: Data
        var words: String { name.isEmpty ? shown.isEmpty ? "名前なし" : shown : name }
    }
    enum Trouble: Error { case kept(OSStatus), signing }

    private static let service = "tsugi.passkeys"
    private static func query(_ id: String? = nil) -> [CFString: Any] {
        var q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrSynchronizable: false]
        if let id { q[kSecAttrAccount] = id }
        return q
    }

    static func all() -> [Item] {
        var q = query()
        q[kSecMatchLimit] = kSecMatchLimitAll
        q[kSecReturnAttributes] = true
        q[kSecReturnData] = true
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let list = out as? [[CFString: Any]] else { return [] }
        return list.compactMap { ($0[kSecValueData] as? Data).flatMap { try? JSONDecoder().decode(Item.self, from: $0) } }.sorted { ($0.owner, $1.made) < ($1.owner, $0.made) }
    }

    static func forget(_ id: String) { SecItemDelete(query(id) as CFDictionary) }

    /// Whether this iPad has a passcode at all; without one nothing here is safe.
    static var able: Bool { LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) }
    static var way: String {
        let c = LAContext()
        _ = c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        return switch c.biometryType { case .faceID: "Face ID"; case .touchID: "Touch ID"; default: "パスコード" }
    }

    /// A new key for one account on one site. One that was there for the same account gives way.
    static func make(owner: String, user: Data, name: String, shown: String, _ proof: LAContext) throws -> (Item, x: Data, y: Data, der: Data) {
        let point: P256.Signing.PublicKey, blob: Data
        #if targetEnvironment(simulator)
        let k = P256.Signing.PrivateKey()
        (point, blob) = (k.publicKey, k.rawRepresentation)
        #else
        var e: Unmanaged<CFError>?
        guard let rule = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, [.privateKeyUsage, .userPresence], &e) else { throw Trouble.signing }
        let k = try SecureEnclave.P256.Signing.PrivateKey(accessControl: rule, authenticationContext: proof)
        (point, blob) = (k.publicKey, k.dataRepresentation)
        #endif
        var id = Data(count: 32)
        guard id.withUnsafeMutableBytes({ SecRandomCopyBytes(kSecRandomDefault, 32, $0.baseAddress!) }) == errSecSuccess else { throw Trouble.signing }
        let item = Item(id: Passkey.text(id), owner: owner, user: user, name: String(name.prefix(128)), shown: String(shown.prefix(128)), made: .now, key: blob)
        var q = query(item.id)
        q[kSecAttrLabel] = "パスキー \(owner)"
        q[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        q[kSecValueData] = try JSONEncoder().encode(item)
        let old = all().filter { $0.owner == owner && $0.user == user }
        let status = SecItemAdd(q as CFDictionary, nil)
        guard status == errSecSuccess else { throw Trouble.kept(status) }
        for o in old { forget(o.id) }
        let raw = point.rawRepresentation
        return (item, raw.prefix(32), raw.suffix(32), point.derRepresentation)
    }

    static func sign(_ item: Item, _ what: Data, _ proof: LAContext) throws -> Data {
        #if targetEnvironment(simulator)
        return try P256.Signing.PrivateKey(rawRepresentation: item.key).signature(for: what).derRepresentation
        #else
        return try SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: item.key, authenticationContext: proof).signature(for: what).derRepresentation
        #endif
    }

    static func hash(_ d: Data) -> Data { Data(SHA256.hash(data: d)) }
}
