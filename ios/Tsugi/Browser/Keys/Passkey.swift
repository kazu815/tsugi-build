import Foundation

/// The bytes of WebAuthn, as the standard lays them down (w3.org/TR/webauthn-3). Only what a key
/// that never leaves this iPad needs. Nothing here signs or keeps anything.
enum Passkey {
    /// Whose keys a page may use. Its own name, or an end of it that is still somebody's own:
    /// never co.jp or github.io, which many share.
    static func owner(_ asked: String?, host: String, site: (String) -> String) -> String? {
        let host = host.lowercased(), id = (asked ?? host).lowercased()
        guard name(host), name(id), host == id || host.hasSuffix("." + id) else { return nil }
        // Below an ending that many share, each name is a site of its own.
        guard site("x." + id) != "x." + id else { return nil }
        return id
    }

    private static func name(_ s: String) -> Bool {
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        return s.count < 254 && parts.count > 1 && parts.allSatisfy { p in !p.isEmpty && p.count < 64 && p.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") } } && !(parts.last ?? "").allSatisfy(\.isNumber)
    }

    static func origin(_ host: String, _ port: Int) -> String { "https://" + host.lowercased() + (port == 0 || port == 443 ? "" : ":\(port)") }

    /// What was asked, by whom. The order and the spelling are fixed.
    static func client(_ type: String, challenge: Data, origin: String) -> Data {
        Data("{\"type\":\"\(type)\",\"challenge\":\"\(text(challenge))\",\"origin\":\"\(origin)\",\"crossOrigin\":false}".utf8)
    }

    /// 0x01: the person was there. 0x04: they proved who they are. 0x40: a new key follows. That it
    /// can't be copied anywhere is said by 0x08 and 0x10 staying away.
    static func data(ownerHash: Data, verified: Bool, new: (id: Data, x: Data, y: Data)? = nil) -> Data {
        var d = ownerHash
        d.append(0x01 | (verified ? 0x04 : 0) | (new == nil ? 0 : 0x40))
        d.append(contentsOf: [0, 0, 0, 0])
        if let new {
            d.append(Data(count: 16))
            d.append(contentsOf: [UInt8(new.id.count >> 8), UInt8(new.id.count & 255)])
            d.append(new.id)
            // {1: 2, 3: -7, -1: 1, -2: x, -3: y}: a point on P-256 for ES256.
            d.append(contentsOf: [0xA5, 0x01, 0x02, 0x03, 0x26, 0x20, 0x01, 0x21, 0x58, 0x20])
            d.append(new.x)
            d.append(contentsOf: [0x22, 0x58, 0x20])
            d.append(new.y)
        }
        return d
    }

    /// {"fmt": "none", "attStmt": {}, "authData": …}: Tsugi doesn't claim to be a certified device.
    static func object(_ data: Data) -> Data {
        func word(_ s: String) -> Data { Data([0x60 | UInt8(s.utf8.count)]) + Data(s.utf8) }
        return Data([0xA3]) + word("fmt") + word("none") + word("attStmt") + Data([0xA0]) + word("authData") + Data([0x59, UInt8(data.count >> 8), UInt8(data.count & 255)]) + data
    }

    static func text(_ d: Data) -> String { d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
    static func bytes(_ s: String) -> Data? {
        let t = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        return Data(base64Encoded: t + String(repeating: "=", count: (4 - t.count % 4) % 4))
    }
}
