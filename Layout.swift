import Foundation

enum Language: String {
    case arabic, english
    var other: Language { self == .arabic ? .english : .arabic }
    var spaceLabel: String { self == .arabic ? "AR" : "EN(US)" }
}

enum Page { case letters, symbols1, symbols2, numeric }
enum ShiftState { case off, once, locked }

enum KeyAction: Equatable {
    case text(String), shift, delete, symbols, letters, nextSymbols, globe, space, enter, gap, tool(Tool)
}

struct Key: Equatable {
    var action: KeyAction
    var label = ""
    var hint = ""
    var alternates: [String] = []
    var weight: Double = 1
    var showsHint = true

    /// Everything the long-press popup offers, the printed hint first.
    var popupOptions: [String] { (hint.isEmpty ? [] : [hint]) + alternates }
}

struct LayoutContext {
    var language: Language
    var page: Page
    var shift: ShiftState
    var arabicDigits: Bool
    var isURLField: Bool
    var returnLabel: String
    /// Beside !#1, left of space, right of space.
    var bottom: [Tool] = Slots.bottomDefault
    var isEmailField = false
    /// The extra key of a number pad: "." for amounts, "+" for phone numbers.
    var numericExtra: String?
    var numberRow = true
    var hints = true
}

enum Layout {
    private static let western = "1234567890".map(String.init)
    private static let eastern = "١٢٣٤٥٦٧٨٩٠".map(String.init)

    private static let arabicRows = [
        ["ض","ص","ث","ق","ف","غ","ع","ه","خ","ح","ج"],
        ["ش","س","ي","ب","ل","ا","ت","ن","م","ك","ط"],
        ["ذ","ء","ؤ","ر","ى","ة","و","ز","ظ","د"]
    ]
    private static let arabicHints = [
        ["+","×","÷","=","/","_","<",">","[","]","|"],
        ["!","@","#","$","%","^","&","*","(",")","~"],
        ["-","'","\"",":","؛","،","؟","ـ","{","}"]
    ]
    private static let arabicAlternates: [String: [String]] = [
        "ا": ["أ","إ","آ","ٱ"], "ل": ["لا","لأ","لإ","لآ"], "ي": ["ئ","ى"],
        "ه": ["ة"], "و": ["ؤ"], "ء": ["ئ","أ","إ"], "ب": ["پ"], "ج": ["چ"],
        "ز": ["ژ"], "ف": ["ڤ"], "ك": ["گ"], "ى": ["ئ"],
        "ذ": ["\u{064E}","\u{064F}","\u{0650}","\u{0651}"],
        "د": ["\u{064B}","\u{064C}","\u{064D}","\u{0652}"]
    ]

    private static let englishRows = ["qwertyuiop", "asdfghjkl", "zxcvbnm"].map { $0.map(String.init) }
    private static let englishHints = [
        ["+","×","÷","=","/","_","<",">","[","]"],
        ["!","@","#","$","%","^","&","*","("],
        ["-","'","\"",":",";",",","?"]
    ]
    private static let englishAlternates: [String: [String]] = [
        "a": ["à","á","â","ä"], "e": ["è","é","ê","ë"], "i": ["ì","í","î","ï"],
        "o": ["ò","ó","ô","ö"], "u": ["ù","ú","û","ü"], "c": ["ç"], "n": ["ñ"],
        "s": ["ß"], "l": [")"]
    ]

    private static let symbols1 = [
        ["+","×","÷","=","/","_","<",">","[","]"],
        ["!","@","#","$","%","^","&","*","(",")"],
        ["-","'","\"",":",";",",","?"]
    ]
    private static let symbols2 = [
        ["`","~","\\","|","{","}","€","£","﷼","¥"],
        ["°","•","○","●","□","■","♤","♡","◇","♧"],
        ["☆","▪","¤","«","»","¡","¿"]
    ]

    private static let symbolAlternates: [String: [String]] = [
        "$": ["ر.س","ج.م","€","£"], "-": ["–","—","•"], "%": ["‰"], "=": ["≠","≈"], "<": ["≤","«"], ">": ["≥","»"],
        "+": ["±"], "/": ["\\"], "*": ["★","•"], "\"": ["“","”","«","»"], "'": ["‘","’"], "&": ["§"], "#": ["№"],
        "!": ["¡"], "?": ["¿"], "•": ["▪"], "°": ["℃","℉"], "¤": ["©","®","™"]
    ]

    static func rows(_ c: LayoutContext) -> [[Key]] {
        let useEastern = c.language == .arabic && c.arabicDigits
        let digits = useEastern ? eastern : western
        let otherDigits = useEastern ? western : eastern
        let numberRow = zip(digits, otherDigits).map {
            Key(action: .text($0), label: $0, alternates: [$1])
        }
        let delete = Key(action: .delete)
        if c.page == .numeric {
            func digit(_ s: String) -> Key { Key(action: .text(s), label: s) }
            let extra = c.numericExtra.map(digit) ?? Key(action: .gap)
            return [["1","2","3"], ["4","5","6"], ["7","8","9"]].map { $0.map(digit) } + [
                [extra, digit("0"), delete],
                [Key(action: .letters, label: c.language == .arabic ? "أ ب ج" : "ABC"), Key(action: .globe),
                 Key(action: .enter, label: c.returnLabel)]
            ]
        }
        var body: [[Key]]

        switch c.page {
        case .letters where c.language == .arabic:
            body = zip(arabicRows, arabicHints).map { row, hints in
                zip(row, hints).map {
                    Key(action: .text($0), label: $0, hint: $1, alternates: arabicAlternates[$0] ?? [])
                }
            }
            body[2].append(delete)
        case .letters:
            let upper = c.shift != .off
            body = zip(englishRows, englishHints).map { row, hints in
                zip(row, hints).map { letter, hint in
                    let shown = upper ? letter.uppercased() : letter
                    let alts = (englishAlternates[letter] ?? []).map { upper && $0 != "ß" ? $0.uppercased() : $0 }
                    return Key(action: .text(shown), label: shown, hint: hint, alternates: alts)
                }
            }
            let gap = Key(action: .gap, weight: 0.5)
            body[1] = [gap] + body[1] + [gap]
            body[2] = [Key(action: .shift, weight: 1.5)] + body[2] + [wide(delete)]
        case .symbols1, .symbols2, .numeric:
            let source = c.page == .symbols1 ? symbols1 : symbols2
            body = source.map { $0.map { Key(action: .text($0), label: $0, alternates: symbolAlternates[$0] ?? []) } }
            if c.language == .arabic && c.page == .symbols1 {
                body[2] = ["-","'","\"",":","؛","،","؟"].map { Key(action: .text($0), label: $0) }
            }
            let next = Key(action: .nextSymbols, label: c.page == .symbols1 ? "1/2" : "2/2", weight: 1.5)
            body[2] = [next] + body[2] + [wide(delete)]
        }

        let toggle = c.page == .letters
            ? Key(action: .symbols, label: "!#1", weight: 1.4)
            : Key(action: .letters, label: c.language == .arabic ? "أ ب ج" : "ABC", weight: 1.4)
        func slot(_ i: Int) -> Key {
            // Web addresses always need a slash beside space.
            if i == 1 && c.isEmailField { return Key(action: .text("@"), label: "@") }
            if i == 1 && c.isURLField { return Key(action: .text("/"), label: "/") }
            switch c.bottom[i] {
            case .globe: return Key(action: .globe)
            case .comma:
                let comma = c.language == .arabic ? "،" : ","
                return Key(action: .text(comma), label: comma, alternates: c.language == .arabic ? ["؛",":"] : [";",":"])
            case .dot:
                let more = c.isURLField || c.isEmailField ? [".com","-","_"] : (c.language == .arabic ? ["،","؟","!","؛","…"] : [",","?","!",";","…"])
                return Key(action: .text("."), label: ".", alternates: more)
            case let tool: return Key(action: .tool(tool))
            }
        }
        let bottom = [
            toggle,
            slot(0),
            slot(1),
            Key(action: .space, label: c.language.spaceLabel, weight: 4.6),
            slot(2),
            Key(action: .enter, label: c.returnLabel, weight: 1.6)
        ]
        if c.page == .letters && !c.numberRow {
            // Digits move to a long press on the top letters.
            body[0] = zip(body[0].indices, body[0]).map { i, key in
                guard i < digits.count else { return key }
                var k = key
                k.alternates = (key.hint.isEmpty ? [] : [key.hint]) + key.alternates.prefix(3)
                k.hint = digits[i]
                return k
            }
        }
        let rows = (c.page == .letters && !c.numberRow ? [] : [numberRow]) + body + [bottom]
        guard !c.hints else { return rows }
        return rows.map { $0.map { key in
            var k = key
            k.showsHint = false
            return k
        } }
    }

    private static func wide(_ key: Key) -> Key {
        var k = key
        k.weight = 1.5
        return k
    }
}
