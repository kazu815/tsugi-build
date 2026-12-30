import Foundation

/// Reading a mail server, as little as it takes: the newest letters of the inbox, never changing
/// anything there. EXAMINE opens the box for reading only, PEEK leaves letters unread.
struct Imap {
    enum Trouble: Error { case refused, broken }
    /// Sends, and gives the next bytes that come; nil when the line is closed.
    var send: (Data) async throws -> Void
    var more: () async throws -> Data?
    private var rest = Data()
    private var number = 0

    init(send: @escaping (Data) async throws -> Void, more: @escaping () async throws -> Data?) { (self.send, self.more) = (send, more) }

    private mutating func line() async throws -> Data {
        while true {
            if let end = rest.firstRange(of: Data([13, 10])) {
                let l = Data(rest[rest.startIndex..<end.lowerBound])
                rest = Data(rest[end.upperBound...])
                return l
            }
            try await fill()
        }
    }
    private mutating func fill() async throws {
        guard let d = try await more(), !d.isEmpty, rest.count < 4_000_000 else { throw Trouble.broken }
        rest.append(d)
    }
    private mutating func take(_ n: Int) async throws -> Data {
        guard n < 1_000_000 else { throw Trouble.broken }
        while rest.count < n { try await fill() }
        let d = Data(rest.prefix(n))
        rest = Data(rest.dropFirst(n))
        return d
    }

    /// One command; the lines that answer it, each with the blocks of bytes that belong to it.
    private mutating func ask(_ command: String) async throws -> [(text: String, blocks: [Data])] {
        number += 1
        let tag = "t\(number)"
        try await send(Data("\(tag) \(command)\r\n".utf8))
        var out: [(String, [Data])] = []
        while out.count < 500 {
            var l = String(decoding: try await line(), as: UTF8.self), blocks: [Data] = []
            while let m = l.range(of: "\\{\\d+\\}$", options: .regularExpression), let n = Int(l[m].dropFirst().dropLast()) {
                blocks.append(try await take(n))
                l = l[..<m.lowerBound] + "{}" + String(decoding: try await line(), as: UTF8.self)
            }
            if l.hasPrefix(tag + " ") {
                guard l.dropFirst(tag.count + 1).uppercased().hasPrefix("OK") else { throw Trouble.refused }
                return out
            }
            out.append((l, blocks))
        }
        throw Trouble.broken
    }

    private static func quoted(_ s: String) throws -> String {
        guard s.allSatisfy({ $0.isASCII && !$0.isNewline && $0 != "\0" }) else { throw Trouble.refused }
        return "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    mutating func enter(_ user: String, _ word: String) async throws {
        guard String(decoding: try await line(), as: UTF8.self).uppercased().hasPrefix("* OK") else { throw Trouble.broken }
        _ = try await ask("LOGIN \(Self.quoted(user)) \(Self.quoted(word))")
    }

    /// The letters that came since then, the newest first.
    mutating func letters(since: Date, most: Int = 8) async throws -> [Letter] {
        let box = try await ask("EXAMINE INBOX")
        guard let n = box.compactMap({ $0.text.hasSuffix(" EXISTS") ? Int($0.text.split(separator: " ").dropFirst().first ?? "") : nil }).last, n > 0 else { return [] }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "d-MMM-yyyy HH:mm:ss Z"
        var out: [Letter] = []
        for l in try await ask("FETCH \(max(1, n - most + 1)):\(n) (INTERNALDATE)") {
            guard let d = l.text.range(of: "INTERNALDATE \"[^\"]+\"", options: .regularExpression), let id = Int(l.text.split(separator: " ").dropFirst().first ?? ""),
                  let date = f.date(from: l.text[d].dropFirst(14).dropLast().trimmingCharacters(in: .whitespaces)), date >= since else { continue }
            guard let body = try await ask("FETCH \(id) (BODY.PEEK[]<0.300000>)").compactMap(\.blocks.first).first else { continue }
            out.append(Letter(body, date))
        }
        return out.sorted { $0.date > $1.date }
    }

    mutating func leave() async { _ = try? await ask("LOGOUT") }
}

/// One letter, taken apart as far as it needs to be to find a code.
struct Letter {
    var date: Date
    /// The sender's address, and whether the mail server itself found that it is genuine.
    var from = "", genuine = false
    var subject = "", text = ""
    var domain: String { String(from.split(separator: "@").last ?? "").lowercased() }

    init(_ raw: Data, _ date: Date) {
        self.date = date
        let (head, body) = Self.parts(raw)
        from = Self.address(head["from"]?.first ?? "")
        subject = Self.words(head["subject"]?.first ?? "")
        // Only the topmost of these was written by the server the letter lies on; the sender may have added others below.
        if let r = head["authentication-results"]?.first?.lowercased(), r.trimmingCharacters(in: .whitespaces).hasPrefix("mx.google.com") {
            genuine = r.range(of: "\\bdmarc=pass\\b", options: .regularExpression) != nil && r.range(of: "header\\.from=\(NSRegularExpression.escapedPattern(for: domain))(?![\\w.-])", options: .regularExpression) != nil
        }
        text = Self.read(head, body, 0)
    }

    static func parts(_ raw: Data) -> ([String: [String]], Data) {
        let end = raw.firstRange(of: Data([13, 10, 13, 10])) ?? raw.firstRange(of: Data([10, 10]))
        let top = end.map { raw[raw.startIndex..<$0.lowerBound] } ?? raw[...], body = end.map { Data(raw[$0.upperBound...]) } ?? Data()
        var head: [String: [String]] = [:], name = "", value = ""
        func keep() { if !name.isEmpty { head[name.lowercased(), default: []].append(value) } }
        for l in String(decoding: top, as: UTF8.self).replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n") {
            if l.first == " " || l.first == "\t" { value += " " + l.trimmingCharacters(in: .whitespaces); continue }
            keep()
            guard let c = l.firstIndex(of: ":") else { name = ""; continue }
            (name, value) = (String(l[..<c]), l[l.index(after: c)...].trimmingCharacters(in: .whitespaces))
        }
        keep()
        return (head, body)
    }

    /// The address itself, not the name that is shown before it: anyone can write anything there.
    static func address(_ s: String) -> String {
        if let a = s.lastIndex(of: "<"), let b = s[a...].firstIndex(of: ">") { return s[s.index(after: a)..<b].trimmingCharacters(in: .whitespaces).lowercased() }
        return s.trimmingCharacters(in: .whitespaces).lowercased()
    }

    private static func value(_ s: String, _ key: String) -> String? {
        guard let r = s.range(of: "(?i);\\s*\(key)\\s*=\\s*(\"[^\"]*\"|[^;\\s]+)", options: .regularExpression), let e = s[r].firstIndex(of: "=") else { return nil }
        return s[s.index(after: e)..<r.upperBound].trimmingCharacters(in: CharacterSet(charactersIn: " \""))
    }

    private static func read(_ head: [String: [String]], _ body: Data, _ depth: Int) -> String {
        let kind = head["content-type"]?.first ?? "text/plain", low = kind.lowercased()
        if low.hasPrefix("multipart/"), let edge = value(kind, "boundary"), depth < 4 {
            let mark = Data("--\(edge)".utf8)
            var pieces: [String] = [], at = body.startIndex
            while let a = body.range(of: mark, in: at..<body.endIndex) {
                let b = body.range(of: mark, in: a.upperBound..<body.endIndex)
                var piece = Data(body[a.upperBound..<(b?.lowerBound ?? body.endIndex)])
                if piece.starts(with: [13, 10]) { piece = Data(piece.dropFirst(2)) } else if piece.first == 10 { piece = Data(piece.dropFirst()) }
                if !piece.starts(with: Data("--".utf8)) { let (h, c) = parts(piece); pieces.append(read(h, c, depth + 1)) }
                guard let b, pieces.count < 12 else { break }
                at = b.lowerBound
            }
            return pieces.joined(separator: "\n")
        }
        guard low.hasPrefix("text/") else { return "" }
        let how = (head["content-transfer-encoding"]?.first ?? "").lowercased()
        let plain: Data = how.contains("base64") ? Data(base64Encoded: body, options: .ignoreUnknownCharacters) ?? Data() : how.contains("quoted") ? unquote(body) : body
        let s = decode(plain, value(kind, "charset") ?? "utf-8")
        return low.hasPrefix("text/html") ? bare(s) : s
    }

    private static func unquote(_ d: Data, mime: Bool = false) -> Data {
        var out = Data(), i = d.startIndex
        func hex(_ b: UInt8) -> UInt8? { UInt8(String(UnicodeScalar(b)), radix: 16) }
        while i < d.endIndex {
            let c = d[i]
            if c == 61, i + 1 < d.endIndex {
                if d[i + 1] == 10 { i += 2; continue }
                if i + 2 < d.endIndex {
                    if d[i + 1] == 13, d[i + 2] == 10 { i += 3; continue }
                    if let a = hex(d[i + 1]), let b = hex(d[i + 2]) { out.append(a << 4 | b); i += 3; continue }
                }
            }
            out.append(mime && c == 95 ? 32 : c)
            i += 1
        }
        return out
    }

    private static func decode(_ d: Data, _ charset: String) -> String {
        let e: String.Encoding? = switch charset.lowercased() {
        case "iso-2022-jp": .iso2022JP
        case "shift_jis", "shift-jis", "windows-31j", "cp932": .shiftJIS
        case "euc-jp": .japaneseEUC
        case "iso-8859-1", "windows-1252": .windowsCP1252
        default: nil
        }
        return e.flatMap { String(data: d, encoding: $0) } ?? String(decoding: d, as: UTF8.self)
    }

    /// =?utf-8?B?…?= in a subject.
    static func words(_ s: String) -> String {
        var out = "", rest = s[...]
        while let r = rest.range(of: "=\\?[^?]+\\?[BbQq]\\?[^?]*\\?=", options: .regularExpression) {
            let p = rest[r].split(separator: "?", omittingEmptySubsequences: false), before = rest[..<r.lowerBound]
            if !before.allSatisfy(\.isWhitespace) || out.isEmpty { out += before }
            if p.count >= 5 { out += decode(p[2].uppercased() == "B" ? Data(base64Encoded: String(p[3])) ?? Data() : unquote(Data(p[3].utf8), mime: true), String(p[1])) }
            rest = rest[r.upperBound...]
        }
        return out + rest
    }

    private static func bare(_ html: String) -> String {
        var s = html
        for (a, b) in [("(?is)<(style|script|head|title)\\b.*?</\\1>", " "), ("(?s)<!--.*?-->", " "), ("(?i)<(br|/p|/div|/td|/tr|/h[1-6]|/li)[^>]*>", "\n"), ("(?s)<[^>]*>", ""), ("(?i)&nbsp;|&#160;|&zwnj;", " "), ("&amp;", "&")] {
            s = s.replacingOccurrences(of: a, with: b, options: .regularExpression)
        }
        return s
    }
}

/// Finding the code in a letter.
enum Code {
    private static let near = "コード|ｺｰﾄﾞ|認証|確認番号|暗証|ワンタイム|パスコード|(?<!注文|会員|電話|郵便|伝票|口座|受付|予約|顧客)番号|code|otp|pin\\b|passcode|one[- ]time|verification"

    static func find(_ l: Letter) -> String? {
        let all = l.subject + "\n" + l.text.prefix(20_000)
        let s = all.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? all
        guard s.range(of: near, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        var best: (String, Double)?
        func look(_ pattern: String, _ worth: Double) {
            guard let r = try? NSRegularExpression(pattern: pattern) else { return }
            let n = s as NSString
            for m in r.matches(in: s, range: NSRange(location: 0, length: n.length)).prefix(60) {
                let g = m.range(at: 1), code = n.substring(with: g).filter { $0 != " " && $0 != "-" }
                // A word about codes shortly before it, or right after it.
                let from = max(0, g.location - 90), before = n.substring(with: NSRange(location: from, length: g.location - from)), end = g.location + g.length, after = n.substring(with: NSRange(location: end, length: min(40, n.length - end)))
                var w = worth
                if let k = before.range(of: "(?i)(\(near))(?!.*(\(near)))", options: .regularExpression) { w += 3 - Double(before.distance(from: k.upperBound, to: before.endIndex)) / 40 } else if after.range(of: "(?i)^.{0,25}(\(near))", options: .regularExpression) != nil { w += 1.5 }
                // Alone on its line, as they usually are.
                if before.range(of: "\\n\\s*$", options: .regularExpression) != nil || before.isEmpty, after.range(of: "^\\s*(\\n|$)", options: .regularExpression) != nil { w += 1.5 }
                if code.count == 6 { w += 1 }
                if code.count == 4, let y = Int(code), (1990...2099).contains(y) { w -= 3 }
                if code.count == 8, code.hasPrefix("20"), let d = Int(code.suffix(4)), (101...1231).contains(d) { w -= 3 }
                if after.range(of: "^\\s*(円|年|月|日|時|分|%|/|:|\\.\\d|px)", options: .regularExpression) != nil || before.range(of: "([¥$#&/:.=]|tel|電話|〒|№|No\\.?)\\s*$", options: [.regularExpression, .caseInsensitive]) != nil && before.range(of: "(\(near))\\s*[:：]\\s*$", options: [.regularExpression, .caseInsensitive]) == nil { w -= 4 }
                if w > (best?.1 ?? 2.4) { best = (code, w) }
            }
        }
        look("(?<![\\dA-Za-z.,\\-])(\\d{4,8})(?![\\dA-Za-z\\-]|[.,]\\d)", 1)
        look("(?<![\\dA-Za-z.,\\-])(\\d{3}[ -]\\d{3})(?![\\dA-Za-z\\-])", 0.8)
        look("(?<![\\dA-Za-z.,\\-/])(?=[A-Z0-9]*\\d)(?=[A-Z0-9]*[A-Z])([A-Z0-9]{5,8})(?![\\dA-Za-z\\-])", 0.3)
        return best?.0
    }

    /// Codes that move money are the person's own to type.
    static func money(site: String, _ l: Letter? = nil) -> Bool {
        let hosts = "bank|ginko|card|credit|pay(pal|pay)|securities|shoken|sbi|rakuten-(sec|bank|card)|nomura|daiwa|monex|matsui|smbc|smfg|mufg|mizuho|resona|jp-?post|jibun|sony.?bank|aeon|saison|epos|jcb|visa|mastercard|amex|americanexpress|orico|jaccs|nicos|dinersclub|viewcard|toho|coin|binance|kraken|bitflyer|gmo-?(aozora|click)|stripe|wise\\.|revolut|merpay|kyash|aozora|yucho|shinkin|norinchukin|ja-?net"
        if site.range(of: hosts, options: [.regularExpression, .caseInsensitive]) != nil { return true }
        guard let l else { return false }
        if l.domain.range(of: hosts, options: [.regularExpression, .caseInsensitive]) != nil { return true }
        return (l.subject + l.text.prefix(6000)).range(of: "振込|送金|振替|出金|引き出し|カード番号|3Dセキュア|3-?D Secure|本人認証サービス|インターネットバンキング|ネットバンク|証券口座|決済を(確定|承認)|お支払いを(確定|承認)|wire transfer|approve (this|the|your) (payment|transfer|purchase)|online banking", options: [.regularExpression, .caseInsensitive]) != nil
    }
}
