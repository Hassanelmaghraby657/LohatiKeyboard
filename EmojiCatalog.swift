import Foundation

struct EmojiItem {
    let base: String
    let tones: [String]     // Empty, or light to dark.
    let words: [Substring]
}

/// The full Unicode set, limited to what this version of iOS can draw.
final class EmojiCatalog {
    struct Group { let title: String; var items: [EmojiItem] }
    private(set) var groups: [Group] = []

    init(text: String, newest: Double) {
        for line in text.split(separator: "\n") {
            if line.hasPrefix("@") {
                groups.append(Group(title: String(line.dropFirst()), items: []))
                continue
            }
            let parts = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard parts.count == 4, !groups.isEmpty, (Double(parts[1]) ?? 99) <= newest else { continue }
            groups[groups.count - 1].items.append(EmojiItem(
                base: String(parts[0]), tones: parts[2].split(separator: " ").map(String.init),
                words: parts[3].split(separator: " ")))
        }
    }

    static func newest(major: Int, minor: Int) -> Double {
        let v = Double(major) + Double(minor) / 100
        if v >= 27.04 { return 18 }
        if v >= 26.04 { return 17 }
        if v >= 18.04 { return 16 }
        if v >= 17.04 { return 15.1 }
        return v >= 16.04 ? 15 : 14
    }

    /// Every typed word must match; whole words come before beginnings of words.
    func search(_ query: String, limit: Int = 60) -> [EmojiItem] {
        let wanted = query.split(whereSeparator: { $0.isWhitespace }).map { Suggester.normalize(String($0)) }.filter { !$0.isEmpty }
        guard !wanted.isEmpty else { return [] }
        var exact: [EmojiItem] = [], partial: [EmojiItem] = []
        for group in groups {
            for item in group.items {
                var whole = true, found = true
                for w in wanted {
                    if item.words.contains(where: { $0 == w || ($0.hasPrefix("ال") && $0.dropFirst(2) == w) }) { continue }
                    whole = false
                    if !item.words.contains(where: { $0.hasPrefix(w) }) { found = false; break }
                }
                if found { if whole { exact.append(item) } else { partial.append(item) } }
            }
        }
        return Array((exact + partial).prefix(limit))
    }
}

/// Recent emoji and the skin tone chosen for each one.
struct EmojiMemory {
    static let limit = 48
    let defaults: UserDefaults

    var recent: [String] { defaults.stringArray(forKey: "recentEmoji") ?? [] }

    func used(_ emoji: String) {
        var list = recent.filter { $0 != emoji }
        list.insert(emoji, at: 0)
        defaults.set(Array(list.prefix(Self.limit)), forKey: "recentEmoji")
    }

    /// 0 is the plain yellow version; 1 to 5 are the tones.
    func shown(_ item: EmojiItem) -> String {
        let tone = (defaults.dictionary(forKey: "emojiTones") as? [String: Int])?[item.base] ?? 0
        return tone > 0 && tone <= item.tones.count ? item.tones[tone - 1] : item.base
    }

    func setTone(_ tone: Int, for item: EmojiItem) {
        var all = (defaults.dictionary(forKey: "emojiTones") as? [String: Int]) ?? [:]
        all[item.base] = tone
        defaults.set(all, forKey: "emojiTones")
    }
}
