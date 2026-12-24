import Foundation

/// Offline word completion, spelling fixes and next-word prediction for one language.
final class Suggester {
    private struct Entry { let norm: String; let word: String; let rank: Int }
    private struct Learned: Codable {
        var words: [String: Int] = [:]
        var next: [String: [String: Int]] = [:]
    }

    let language: Language
    private let entries: [Entry]            // sorted by norm
    private let best: [String: Entry]       // most common spelling for each norm
    private let known: Set<String>
    private var learned = Learned()
    private let fileURL: URL?
    private static let maxWords = 3000

    init(language: Language, words: [String], storage: URL?) {
        self.language = language
        var best: [String: Entry] = [:]
        entries = words.enumerated().map { rank, word in
            let e = Entry(norm: Self.normalize(word), word: word, rank: rank)
            if best[e.norm] == nil { best[e.norm] = e }
            return e
        }.sorted { ($0.norm, $0.rank) < ($1.norm, $1.rank) }
        self.best = best
        known = Set(words)
        fileURL = storage?.appendingPathComponent("learned-\(language.rawValue).json")
        if let fileURL, let data = try? Data(contentsOf: fileURL),
           let saved = try? JSONDecoder().decode(Learned.self, from: data) { learned = saved }
    }

    /// Folds spellings people type interchangeably, so "احمد" finds "أحمد".
    static func normalize(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        for u in s.lowercased().unicodeScalars {
            switch u.value {
            case 0x0622, 0x0623, 0x0625, 0x0671: out.append("\u{0627}")
            case 0x0629: out.append("\u{0647}")
            case 0x0649: out.append("\u{064A}")
            case 0x064B...0x0652, 0x0640, 0x27, 0x2019: continue
            default: out.append(u)
            }
        }
        return String(out)
    }

    /// The word being typed, and the finished word before it (nil at the start of a sentence).
    static func split(_ context: String) -> (current: String, previous: String?) {
        func isWord(_ c: Character) -> Bool { c.isLetter || c == "'" || c == "’" }
        let current = String(context.reversed().prefix(while: isWord).reversed())
        let rest = context.dropLast(current.count)
        let trimmed = rest.reversed().drop { $0 == " " }
        guard trimmed.count < rest.count else { return (current, nil) }
        let previous = String(trimmed.prefix(while: isWord).reversed())
        return (current, previous.isEmpty ? nil : previous)
    }

    func suggestions(for context: String) -> [String] {
        let (current, previous) = Self.split(context)
        let following = previous.flatMap { learned.next[$0.lowercased()] } ?? [:]
        if current.isEmpty {
            return following.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(3).map(\.key)
        }
        let norm = Self.normalize(current)
        guard !norm.isEmpty, current.count <= 30 else { return [] }

        var scored: [String: Double] = [:]
        func offer(_ word: String, _ cost: Double) {
            let bonus = Double(following[word] ?? 0) * 3 + Double(min(learned.words[word] ?? 0, 10)) * 0.4
            scored[word] = min(scored[word] ?? .infinity, cost - bonus)
        }
        for e in matches(prefix: norm) {
            offer(e.word, log(Double(e.rank + 2)) + (e.norm == norm ? -3 : 0))
        }
        for (word, count) in learned.words where count >= 2 && !known.contains(word) {
            if Self.normalize(word).hasPrefix(norm) { offer(word, 7) }
        }
        if language == .arabic && scored.count < 3 && norm.count >= 4 {
            for prefix in ["وال", "بال", "و", "ف", "ب", "ل"] where norm.hasPrefix(prefix) {
                let stem = String(norm.dropFirst(prefix.count))
                guard stem.count >= 3 else { continue }
                for e in matches(prefix: stem).prefix(200) { offer(prefix + e.word, log(Double(e.rank + 2)) + 3) }
                break
            }
        }
        // Rare "words" such as "teh" are usually typos, so they get corrections too.
        let ownRank = best[norm]?.rank ?? .max
        if ownRank > 5000 && norm.count >= 3 {
            for e in corrections(norm) where e.rank < ownRank {
                // A shorter word is a weak guess while someone is still typing.
                let penalty = e.norm.count < norm.count ? 6.0 : (e.norm.count == norm.count ? 3.0 : 2.0)
                offer(e.word, log(Double(e.rank + 2)) + penalty)
            }
        }
        scored[current] = nil
        scored[current.lowercased()] = nil
        let top = scored.sorted { ($0.value, $0.key) < ($1.value, $1.key) }.prefix(3).map(\.key)
        return top.map { match(case: current, $0) }
    }

    // MARK: Auto replace

    private static let contractions = [
        "dont": "don't", "cant": "can't", "wont": "won't", "im": "I'm", "ive": "I've", "didnt": "didn't",
        "doesnt": "doesn't", "isnt": "isn't", "wasnt": "wasn't", "arent": "aren't", "werent": "weren't",
        "couldnt": "couldn't", "wouldnt": "wouldn't", "shouldnt": "shouldn't", "havent": "haven't",
        "hasnt": "hasn't", "youre": "you're", "theyre": "they're", "thats": "that's", "whats": "what's", "i": "I"
    ]
    private static let jargon: Set<String> = [
        "json", "yaml", "html", "css", "php", "sql", "ssh", "ssl", "tls", "vpn", "vlan", "dns", "dhcp", "nat", "api",
        "repo", "git", "async", "regex", "odoo", "sophos", "jira", "docker", "nginx", "ipa", "apk", "sdk", "ios",
        "kotlin", "laravel", "xcode", "config", "admin", "init", "env", "cron", "sudo", "bash", "orm", "crud", "erp", "pos"
    ]
    private static let keyRows = ["qwertyuiop", "asdfghjkl", "zxcvbnm"].map(Array.init)

    /// A replacement only when it is close to certain; otherwise nil and the text stays as typed.
    func autocorrection(for typed: String) -> String? {
        let lower = typed.lowercased()
        if language == .english {
            if let fixed = Self.contractions[lower], typed != fixed { return match(case: typed, fixed) }
            // Capitals inside a word usually mean a name, a brand or an acronym.
            if typed.dropFirst().contains(where: \.isUppercase) { return nil }
            if Self.jargon.contains(lower) { return nil }
        }
        guard typed.count >= 3, typed.count <= 20, (learned.words[canonical(typed)] ?? 0) < 2 else { return nil }
        let word = language == .english ? lower : typed
        let norm = Self.normalize(word)

        if known.contains(word) {
            // "teh" is in the word list, but a very common swap of the same letters is far likelier.
            guard language == .english, let own = best[norm], own.rank > 8000 else { return nil }
            let swaps = Self.swaps(Array(norm)).compactMap { best[$0] }.filter { $0.rank < 1000 }
            return swaps.count == 1 ? match(case: typed, swaps[0].word) : nil
        }
        if let variant = best[norm] { return variant.rank < 20_000 ? match(case: typed, variant.word) : nil }
        if language == .arabic && isInflected(norm) { return nil }
        guard norm.count >= 4 || (language == .english && norm.count == 3) else { return nil }

        let ranked = corrections(norm).compactMap { e -> (word: String, cost: Double)? in
            guard e.rank < 12_000, let slip = Self.slip(from: Array(norm), to: Array(e.norm)), slip < 4 else { return nil }
            if language == .arabic || norm.count == 3 { guard slip < 0.5 else { return nil } }
            return (e.word, log(Double(e.rank + 20)) + slip * 3)
        }.sorted { $0.cost < $1.cost }
        guard let first = ranked.first else { return nil }
        if ranked.count > 1 && ranked[1].cost - first.cost < 0.9 { return nil }
        return match(case: typed, first.word)
    }

    /// The user undid a replacement, so this word is theirs from now on.
    func accept(_ word: String) {
        learned.words[canonical(word), default: 0] += 2
    }

    private static func swaps(_ c: [Character]) -> [String] {
        guard c.count > 1 else { return [] }
        return (0..<(c.count - 1)).filter { c[$0] != c[$0 + 1] }.map { i in
            var t = c
            t.swapAt(i, i + 1)
            return String(t)
        }
    }

    /// How unusual a one-letter slip is: 0 for swapped letters, up to 3 for a wrong first letter.
    private static func slip(from a: [Character], to b: [Character]) -> Double? {
        var i = 0
        while i < min(a.count, b.count), a[i] == b[i] { i += 1 }
        let start = i == 0 ? 1.5 : 0
        if a.count == b.count {
            guard i < a.count else { return 0 }
            if i + 1 < a.count, a[i] == b[i + 1], a[i + 1] == b[i] { return start }
            return start + (areNeighbours(a[i], b[i]) ? 0.8 : 1.5)
        }
        let long = a.count > b.count ? a : b
        let doubled = i > 0 && i < long.count && long[i] == long[i - 1]
        if doubled { return start + 0.2 }
        // Dropping a letter someone did type ("vlan", "async") is a poor guess for short words.
        return start + (a.count > b.count ? (a.count >= 8 ? 1.2 : 9) : 0.9)
    }

    private static func areNeighbours(_ x: Character, _ y: Character) -> Bool {
        for row in keyRows {
            if let i = row.firstIndex(of: x), let j = row.firstIndex(of: y) { return abs(i - j) == 1 }
        }
        return false
    }

    /// Arabic joins small words to others ("وهنكلمهم"), so an unlisted word is often still correct.
    private func isInflected(_ norm: String) -> Bool {
        let prefixes = ["", "وال", "بال", "كال", "فال", "ال", "لل", "وب", "وه", "وي", "هي", "هن", "هت", "بي", "بن", "بت",
                        "مي", "مت", "من", "ما", "و", "ف", "ب", "ل", "ك", "س", "ه", "ح", "م", "ت", "ي", "ن", "ا"]
        let suffixes = ["", "هم", "ها", "نا", "كم", "ني", "وا", "ين", "ات", "ون", "ه", "ك", "ي", "ش", "ت", "و"]
        for p in prefixes where norm.hasPrefix(p) {
            let rest = norm.dropFirst(p.count)
            for s in suffixes where !(p.isEmpty && s.isEmpty) && rest.hasSuffix(s) {
                let stem = rest.dropLast(s.count)
                if stem.count >= 3, best[String(stem)] != nil { return true }
            }
        }
        return false
    }

    func learn(_ word: String, after previous: String?) {
        let w = canonical(word)
        guard w.count >= 2, w.count <= 30 else { return }
        learned.words[w, default: 0] += 1
        if let previous { learned.next[previous.lowercased(), default: [:]][w, default: 0] += 1 }
        if learned.words.count > Self.maxWords {
            learned.words = learned.words.filter { $0.value > 1 }
            if learned.words.count > Self.maxWords { learned.words = [:] }
        }
        if learned.next.count > Self.maxWords {
            learned.next = learned.next.filter { $0.value.values.contains { $0 > 1 } }
            if learned.next.count > Self.maxWords { learned.next = [:] }
        }
    }

    func save() {
        guard let fileURL, let data = try? JSONEncoder().encode(learned) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    func forget() {
        learned = Learned()
        if let fileURL { try? FileManager.default.removeItem(at: fileURL) }
    }

    // MARK: Lookup

    private func canonical(_ word: String) -> String {
        guard language == .english else { return word }
        let lower = word.lowercased()
        return lower == "i" || lower.hasPrefix("i'") ? "I" + lower.dropFirst() : lower
    }

    private func matches(prefix: String) -> ArraySlice<Entry> {
        var low = 0, high = entries.count
        while low < high {
            let mid = (low + high) / 2
            if entries[mid].norm < prefix { low = mid + 1 } else { high = mid }
        }
        var end = low
        while end < entries.count, entries[end].norm.hasPrefix(prefix) { end += 1 }
        return entries[low..<end]
    }

    private func corrections(_ word: String) -> [Entry] {
        let letters = Array(language == .arabic ? "ابتثجحخدذرزسشصضطظعغفقكلمنهويءؤئ" : "abcdefghijklmnopqrstuvwxyz")
        let c = Array(word)
        var found: [String: Entry] = [:]
        func check(_ a: [Character]) {
            let s = String(a)
            if let e = best[s] { found[s] = e }
        }
        for i in 0...c.count {
            if i < c.count {
                var d = c; d.remove(at: i); check(d)
                for l in letters { var r = c; r[i] = l; check(r) }
                if i + 1 < c.count { var t = c; t.swapAt(i, i + 1); check(t) }
            }
            for l in letters { var n = c; n.insert(l, at: i); check(n) }
        }
        return Array(found.values)
    }

    private func match(case typed: String, _ word: String) -> String {
        guard language == .english, let first = typed.first, first.isUppercase else { return word }
        if typed.count > 1 && typed == typed.uppercased() { return word.uppercased() }
        return word.prefix(1).uppercased() + word.dropFirst()
    }
}
