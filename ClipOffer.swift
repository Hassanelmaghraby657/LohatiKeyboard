import Foundation

/// Something just copied that the bar above the keys offers to paste.
struct ClipOffer: Equatable {
    /// Seconds an offer stays available after the keyboard first sees it.
    static let lifetime: TimeInterval = 300

    let code: String?
    /// The whole copied text; nil when it is nothing more than the code.
    let text: String?

    init?(copied: String, code: String?) {
        let trimmed = copied.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, copied.count <= 20_000 else { return nil }
        self.code = code
        text = code != nil && CodeFinder.isBareCode(copied) ? nil : copied
    }
}

/// Finds a one-time code of 4 to 8 digits inside a copied message.
enum CodeFinder {
    private static let maxLength = 600
    private static let maxDistance = 60

    // Patterns run on text whose digits were already turned into 0-9.
    static let barePattern = #"^\s*(?:G-)?(\d{4,8}|\d{3}[- ]\d{3})\s*$"#
    static let domainPattern = #"(?m)^@\S+\s+#(\d{4,8})(?!\d)"#
    static let keywordPattern = #"(?i)(?<![a-z])(?:code|otp|pin|passcode|password|verification|verify)(?![a-z])|رمز|كود|تحقق|تفعيل|كلمة (?:ال)?(?:مرور|سر)|الرقم السري"#
    static let candidatePattern = #"(?i)(?<![a-z\d/*+\$€£])(?<!\d[ .,:\-])(?<!(?:sar|sr|usd|egp|aed|amount|amount of|card|ending|ending in|ending with|call|ريال|مبلغ|بطاقة|بطاقتك|المنتهية ب|المنتهية بـ|تنتهي ب|تنتهي بـ|اتصل على|اتصل ب|اتصل بـ)[ :]{0,2})(?:\d{3}[- ]\d{3}(?! \d)|\d{4,8})(?![a-z\d/%*])(?![.,:\-]\d)(?! ?(?:sar|sr|usd|egp|aed|ريال|ر\.س|جنيه|ج\.م|درهم|دينار|[\$€£]))"#

    private static let bare = try! NSRegularExpression(pattern: barePattern)
    private static let domain = try! NSRegularExpression(pattern: domainPattern)
    private static let keyword = try! NSRegularExpression(pattern: keywordPattern)
    private static let candidate = try! NSRegularExpression(pattern: candidatePattern)

    static func isBareCode(_ text: String) -> Bool {
        text.count <= 40 && first(bare, in: plain(text)) != nil
    }

    static func code(in original: String) -> String? {
        guard original.count <= maxLength else { return nil }
        let text = plain(original)
        if let found = first(bare, in: text) ?? first(domain, in: text) { return digits(found) }

        let ns = text as NSString
        let all = NSRange(location: 0, length: ns.length)
        let words = keyword.matches(in: text, range: all).map(\.range)
        guard !words.isEmpty else { return nil }

        var best: (code: String, cost: Int)?
        for match in candidate.matches(in: text, range: all) {
            let place = match.range
            // The number closest to a word such as "code" wins, preferably one that follows it.
            let cost = words.compactMap { word -> Int? in
                let follows = word.location < place.location
                let gap = follows ? place.location - NSMaxRange(word) : word.location - NSMaxRange(place)
                return gap > maxDistance ? nil : gap + (follows ? 0 : 15)
            }.min()
            guard var total = cost else { continue }
            let number = digits(ns.substring(with: place))
            if number.count == 6 { total -= 10 }
            if number.count == 4, number.hasPrefix("19") || number.hasPrefix("20") { total += 30 }
            if best == nil || total < best!.cost { best = (number, total) }
        }
        return best?.code
    }

    /// Arabic and Persian digits become 0-9, and invisible direction marks are dropped.
    static func plain(_ text: String) -> String {
        var out = String.UnicodeScalarView()
        for u in text.unicodeScalars {
            switch u.value {
            case 0x0660...0x0669: out.append(Unicode.Scalar(UInt8(u.value - 0x0660 + 48)))
            case 0x06F0...0x06F9: out.append(Unicode.Scalar(UInt8(u.value - 0x06F0 + 48)))
            case 0x200B...0x200F, 0x202A...0x202E, 0x2066...0x2069, 0xFEFF: continue
            case 0x00A0: out.append(" ")
            default: out.append(u)
            }
        }
        return String(out)
    }

    private static func first(_ regex: NSRegularExpression, in text: String) -> String? {
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return ns.substring(with: match.range(at: 1))
    }

    private static func digits(_ text: String) -> String { text.filter(\.isNumber) }
}
