import Foundation

struct PersonalItem: Codable, Equatable {
    var value: String
    var count = 0
    var manual = false
    var lastUsed = Date()
}

/// Rules for the long things people type again and again: emails and phone numbers.
enum PersonalText {
    static let emailPattern = #"^[A-Za-z0-9][A-Za-z0-9._%+\-]*@[A-Za-z0-9](?:[A-Za-z0-9\-]*\.)+[A-Za-z]{2,}$"#
    static let phonePattern = #"^(?:(?:\+|00)[1-9]\d{8,13}|0[1-9]\d{7,9}|(?:9665|201)\d{8,9})$"#
    private static let ending: Set<Character> = [".", ",", "!", "?", ";", ":", ")", "؟", "،", "؛"]

    /// The unbroken run of characters just before the cursor, exactly as written.
    static func token(in context: String) -> String {
        String(context.reversed().prefix { !$0.isWhitespace }.reversed())
    }

    /// The email or phone number that `token` spells in full, or nil. One-time codes are too short
    /// to match, and card numbers do not start like a phone number.
    static func complete(_ token: String) -> String? {
        var text = CodeFinder.plain(token)
        while let last = text.last, ending.contains(last) { text.removeLast() }
        guard text.count <= 80 else { return nil }
        let isEmail = text.range(of: emailPattern, options: .regularExpression) != nil
        let isPhone = text.range(of: phonePattern, options: .regularExpression) != nil
        return isEmail || isPhone ? text : nil
    }

    /// The same number written locally and internationally; the first form is used to compare.
    static func forms(of value: String) -> [String] {
        let text = CodeFinder.plain(value)
        guard text.range(of: phonePattern, options: .regularExpression) != nil else { return [value] }
        var international = text
        if text.hasPrefix("00") {
            international = String(text.dropFirst(2))
        } else if text.hasPrefix("+") {
            international = String(text.dropFirst())
        }
        // Saudi and Egyptian mobile numbers.
        for (country, start, length) in [("966", "5", 9), ("20", "1", 10)] {
            var local: String?
            if international.hasPrefix(country + start), international.count == country.count + length {
                local = String(international.dropFirst(country.count))
            } else if text.hasPrefix("0" + start), text.count == length + 1 {
                local = String(text.dropFirst())
            }
            if let local { return ["0" + local, "+" + country + local, "00" + country + local, country + local] }
        }
        return text.hasPrefix("+") || text.hasPrefix("00") ? ["+" + international, "00" + international] : [text]
    }

    static func key(_ value: String) -> String { CodeFinder.plain(forms(of: value).first ?? value).lowercased() }
}

/// The user's own emails, numbers and phrases, stored only inside the keyboard's private container.
final class PersonalStore {
    static let limit = 60
    /// Times something is typed before it is suggested.
    static let needed = 2
    private(set) var items: [PersonalItem] = []
    private let url: URL?

    init(directory: URL?) {
        if let directory { try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true) }
        url = directory?.appendingPathComponent("personal.json")
        if let url, let data = try? Data(contentsOf: url),
           let saved = try? JSONDecoder().decode([PersonalItem].self, from: data) { items = saved }
    }

    /// What the settings page lists and the bar can offer, most used first.
    var visible: [PersonalItem] {
        items.filter { $0.manual || $0.count >= Self.needed }
            .sorted { ($0.count, $0.lastUsed) > ($1.count, $1.lastUsed) }
    }

    func matches(_ token: String, minimum: Int, limit: Int) -> [String] {
        let typed = CodeFinder.plain(token).lowercased()
        guard typed.count >= minimum else { return [] }
        var found: [String] = []
        for item in visible where found.count < limit {
            // Someone who starts with +20 gets the number written that way.
            guard let form = PersonalText.forms(of: item.value).first(where: { CodeFinder.plain($0).lowercased().hasPrefix(typed) }),
                  form.count > typed.count else { continue }
            found.append(form)
        }
        return found
    }

    /// Counts one use of something typed in full or picked from the bar.
    func used(_ value: String) {
        let key = PersonalText.key(value)
        if let i = items.firstIndex(where: { PersonalText.key($0.value) == key }) {
            items[i].count += 1
            items[i].lastUsed = Date()
        } else {
            items.append(PersonalItem(value: value, count: 1))
            trim()
        }
        save()
    }

    /// Adds an entry by hand, or replaces the one being edited.
    func set(_ value: String, replacing old: String?) {
        let key = PersonalText.key(value)
        var count = items.first { PersonalText.key($0.value) == key }?.count ?? 0
        if let old, let previous = items.first(where: { $0.value == old }) { count = max(count, previous.count) }
        items.removeAll { PersonalText.key($0.value) == key || $0.value == old }
        items.append(PersonalItem(value: value, count: count, manual: true))
        trim()
        save()
    }

    func remove(_ value: String) {
        let key = PersonalText.key(value)
        items.removeAll { PersonalText.key($0.value) == key }
        save()
    }

    /// Drops what was learned and keeps what the user added.
    func forgetLearned() {
        items.removeAll { !$0.manual }
        save()
    }

    private func trim() {
        while items.count > Self.limit,
              let oldest = items.filter({ !$0.manual }).min(by: { ($0.count, $0.lastUsed) < ($1.count, $1.lastUsed) }),
              let i = items.firstIndex(of: oldest) {
            items.remove(at: i)
        }
    }

    private func save() {
        guard let url, let data = try? JSONEncoder().encode(items) else { return }
        #if os(iOS)
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try? data.write(to: url, options: .atomic)
        #endif
    }
}

/// Follows an email or number while it is typed and reports it once, when the user moves on.
struct PersonalTracker {
    private(set) var pending: String?

    /// `typed` is false when the text changed without a key press, such as moving to another field.
    mutating func update(token: String, typed: Bool) -> String? {
        let text = CodeFinder.plain(token)
        var finished: String?
        if let current = pending, text.isEmpty || !(text.hasPrefix(current) || current.hasPrefix(text)) {
            finished = current
            pending = nil
        }
        if typed { pending = PersonalText.complete(token) }
        return finished
    }

    mutating func finish() -> String? {
        defer { pending = nil }
        return pending
    }
}
