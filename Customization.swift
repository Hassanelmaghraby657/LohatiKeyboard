import Foundation

/// Buttons that can be placed on the toolbar or in the bottom row.
enum Tool: String, CaseIterable {
    case globe, emoji, translate, clipboard, settings, dismiss, comma, dot

    var title: String {
        switch self {
        case .globe: return "اللغة"
        case .emoji: return "إيموجي"
        case .translate: return "ترجمة"
        case .clipboard: return "الحافظة"
        case .settings: return "الإعدادات"
        case .dismiss: return "إخفاء"
        case .comma: return "فاصلة"
        case .dot: return "نقطة"
        }
    }

    var symbol: String? {
        switch self {
        case .globe: return "globe"
        case .emoji: return "face.smiling"
        case .translate: return "character.bubble"
        case .clipboard: return "doc.on.clipboard"
        case .settings: return "gearshape"
        case .dismiss: return "keyboard.chevron.compact.down"
        case .comma, .dot: return nil
        }
    }
}

enum Slots {
    static let toolbarDefault: [Tool] = [.emoji, .translate, .clipboard, .settings, .dismiss]
    static let toolbarOptions: [Tool] = [.emoji, .translate, .clipboard, .settings, .dismiss, .globe]
    /// Beside !#1, left of space, right of space.
    static let bottomDefault: [Tool] = [.globe, .emoji, .dot]
    static let bottomOptions: [Tool] = [.globe, .emoji, .comma, .dot, .clipboard, .translate, .dismiss]

    /// Puts `tool` in a slot. If it already sits in another slot, the two swap places.
    static func assign(_ tool: Tool, to index: Int, in slots: [Tool]) -> [Tool] {
        guard slots.indices.contains(index) else { return slots }
        var result = slots
        if let other = slots.firstIndex(of: tool) {
            result.swapAt(index, other)
        } else if slots[index] == .settings {
            return slots    // Settings can be moved but never lost.
        } else {
            result[index] = tool
        }
        return result
    }

    static func decode(_ raw: [String]?, options: [Tool], fallback: [Tool]) -> [Tool] {
        let tools = (raw ?? []).compactMap(Tool.init(rawValue:)).filter(options.contains)
        let valid = tools.count == fallback.count && Set(tools).count == tools.count
            && (!fallback.contains(.settings) || tools.contains(.settings))
        return valid ? tools : fallback
    }
}

/// Colours as 0xRRGGBB. Dark values are used only by themes that follow the phone's appearance.
struct Palette {
    let background, key, special, space, pressed, popup, text, hint, accent: UInt32

    static let highContrast = Palette(
        background: 0x000000, key: 0x1A1A1A, special: 0x000000, space: 0x1A1A1A, pressed: 0x5A5A00,
        popup: 0x1A1A1A, text: 0xFFE600, hint: 0xFFFFFF, accent: 0x7DF9FF)
}

/// Every theme keeps the keys clearly lighter than what is behind them.
enum ThemeName: String, CaseIterable {
    case samsung, burgundy, black, white, ocean, rose, forest, violet, sand

    var title: String {
        switch self {
        case .samsung: return "تلقائي"
        case .burgundy: return "برغندي"
        case .black: return "أسود"
        case .white: return "أبيض"
        case .ocean: return "أزرق"
        case .rose: return "وردي"
        case .forest: return "أخضر"
        case .violet: return "بنفسجي"
        case .sand: return "رملي"
        }
    }

    var isDark: Bool? {
        switch self {
        case .samsung: return nil
        case .burgundy, .black, .ocean, .forest, .violet: return true
        case .white, .rose, .sand: return false
        }
    }

    func palette(dark: Bool) -> Palette {
        switch self {
        case .samsung:
            return dark
                ? Palette(background: 0x050506, key: 0x3F3F44, special: 0x26262A, space: 0x4C4C52, pressed: 0x6A6A72,
                          popup: 0x2F2F35, text: 0xF4F4F6, hint: 0xBCBCC4, accent: 0x8AB0FF)
                : ThemeName.white.palette(dark: false)
        case .burgundy:
            return Palette(background: 0x1A040A, key: 0x6A1B32, special: 0x43101F, space: 0x7A2440, pressed: 0xA33A5B,
                           popup: 0x571529, text: 0xFFF5F7, hint: 0xEFBECB, accent: 0xFFB8C9)
        case .black:
            return Palette(background: 0x000000, key: 0x2E2E32, special: 0x1A1A1D, space: 0x3A3A3F, pressed: 0x5C5C64,
                           popup: 0x26262A, text: 0xFFFFFF, hint: 0xB4B4BC, accent: 0x8AB0FF)
        case .white:
            return Palette(background: 0xD5D8DF, key: 0xFFFFFF, special: 0xBCC1CB, space: 0xFFFFFF, pressed: 0xA5ABB8,
                           popup: 0xFFFFFF, text: 0x111113, hint: 0x4B4E57, accent: 0x173EA5)
        case .ocean:
            return Palette(background: 0x04121F, key: 0x1D4B78, special: 0x103050, space: 0x25598C, pressed: 0x3A70A3,
                           popup: 0x1B4468, text: 0xF1F8FF, hint: 0xB4D3EE, accent: 0x86DAFF)
        case .rose:
            return Palette(background: 0xEBB9C8, key: 0xFFF6F8, special: 0xE09BB0, space: 0xFFF6F8, pressed: 0xD88BA3,
                           popup: 0xFFFFFF, text: 0x3A0B19, hint: 0x5E2335, accent: 0x7A0F34)
        case .forest:
            return Palette(background: 0x05130D, key: 0x24533F, special: 0x143326, space: 0x2D634C, pressed: 0x3F7058,
                           popup: 0x24503D, text: 0xF0FBF5, hint: 0xB4DAC7, accent: 0x8CEBBB)
        case .violet:
            return Palette(background: 0x100820, key: 0x47307A, special: 0x2C1C50, space: 0x543A8C, pressed: 0x7658B0,
                           popup: 0x432E70, text: 0xF8F4FF, hint: 0xD0C0EE, accent: 0xDCC4FF)
        case .sand:
            return Palette(background: 0xD9C6A3, key: 0xFFFAF0, special: 0xC6AE82, space: 0xFFFAF0, pressed: 0xBFA777,
                           popup: 0xFFFFFF, text: 0x2B1E08, hint: 0x4D3A17, accent: 0x5E2F00)
        }
    }
}

enum KeyShape: String, CaseIterable {
    case rounded, pill, square, flat

    var title: String {
        switch self {
        case .rounded: return "سامسونج"
        case .pill: return "دائري"
        case .square: return "مربع"
        case .flat: return "بدون إطار"
        }
    }
    var radius: Double {
        switch self {
        case .rounded, .flat: return 7
        case .pill: return 16
        case .square: return 1.5
        }
    }
}

enum HoldDelay: String, CaseIterable {
    case short, normal, long
    var title: String { self == .short ? "قصيرة" : (self == .normal ? "عادية" : "طويلة") }
    var seconds: Double { self == .short ? 0.26 : (self == .normal ? 0.38 : 0.55) }
}

enum SwipeFeel: String, CaseIterable {
    case light, normal, firm
    var title: String { self == .light ? "خفيفة" : (self == .normal ? "عادية" : "قوية") }
    var distance: Double { self == .light ? 24 : (self == .normal ? 36 : 58) }
}

struct Shortcut: Codable, Equatable {
    var key: String
    var text: String
}

/// Everything the user can change, kept in the keyboard's own storage.
struct Prefs: Equatable {
    var theme = ThemeName.samsung
    var shape = KeyShape.rounded
    var highContrast = false
    var height = 1.0
    var font = 1.0
    var numberRow = true
    var hints = true
    var arabicDigits = true
    var toolbarOn = true
    var bottom = Slots.bottomDefault
    var toolbar = Slots.toolbarDefault
    var predictive = true
    var autoReplace = true
    var emojiHints = true
    var learning = true
    var clipOffers = true
    var onlineTranslate = true
    var haptics = true
    var preview = true
    var hold = HoldDelay.normal
    var swipe = SwipeFeel.normal
    var shortcuts = Prefs.starterShortcuts

    static let heightRange = 0.8...1.35
    static let fontRange = 0.85...1.3
    static let starterShortcuts = [
        Shortcut(key: "سع", text: "السلام عليكم ورحمة الله"),
        Shortcut(key: "صخ", text: "صباح الخير"),
        Shortcut(key: "omw", text: "On my way")
    ]

    init() {}

    init(from d: UserDefaults) {
        func flag(_ key: String, _ fallback: Bool) -> Bool { d.object(forKey: key) == nil ? fallback : d.bool(forKey: key) }
        func number(_ key: String, _ range: ClosedRange<Double>) -> Double? {
            d.object(forKey: key) == nil ? nil : min(max(d.double(forKey: key), range.lowerBound), range.upperBound)
        }
        theme = ThemeName(rawValue: d.string(forKey: "theme") ?? "") ?? .samsung
        shape = KeyShape(rawValue: d.string(forKey: "keyShape") ?? "") ?? .rounded
        highContrast = flag("highContrast", false)
        // Version 0.3 stored three named sizes.
        let oldSize: Double
        switch d.string(forKey: "keySize") {
        case "small": oldSize = 0.9
        case "large": oldSize = 1.13
        default: oldSize = 1
        }
        height = number("height", Self.heightRange) ?? oldSize
        font = number("font", Self.fontRange) ?? 1
        numberRow = flag("numberRow", true)
        hints = flag("hints", true)
        arabicDigits = flag("arabicDigits", true)
        toolbarOn = flag("toolbarOn", true)
        bottom = Slots.decode(d.stringArray(forKey: "bottomSlots"), options: Slots.bottomOptions, fallback: Slots.bottomDefault)
        toolbar = Slots.decode(d.stringArray(forKey: "toolbarSlots"), options: Slots.toolbarOptions, fallback: Slots.toolbarDefault)
        predictive = flag("predictive", true)
        autoReplace = flag("autoReplace", true)
        emojiHints = flag("emojiHints", true)
        learning = flag("learning", true)
        clipOffers = flag("clipOffers", true)
        onlineTranslate = flag("onlineTranslate", true)
        haptics = flag("haptics", true)
        preview = flag("preview", true)
        hold = HoldDelay(rawValue: d.string(forKey: "hold") ?? "") ?? .normal
        swipe = SwipeFeel(rawValue: d.string(forKey: "swipe") ?? "") ?? .normal
        if let data = d.data(forKey: "shortcuts"), let saved = try? JSONDecoder().decode([Shortcut].self, from: data) {
            shortcuts = saved
        }
    }

    func save(to d: UserDefaults) {
        d.set(theme.rawValue, forKey: "theme")
        d.set(shape.rawValue, forKey: "keyShape")
        d.set(highContrast, forKey: "highContrast")
        d.set(height, forKey: "height")
        d.set(font, forKey: "font")
        d.set(numberRow, forKey: "numberRow")
        d.set(hints, forKey: "hints")
        d.set(arabicDigits, forKey: "arabicDigits")
        d.set(toolbarOn, forKey: "toolbarOn")
        d.set(bottom.map(\.rawValue), forKey: "bottomSlots")
        d.set(toolbar.map(\.rawValue), forKey: "toolbarSlots")
        d.set(predictive, forKey: "predictive")
        d.set(autoReplace, forKey: "autoReplace")
        d.set(emojiHints, forKey: "emojiHints")
        d.set(learning, forKey: "learning")
        d.set(clipOffers, forKey: "clipOffers")
        d.set(onlineTranslate, forKey: "onlineTranslate")
        d.set(haptics, forKey: "haptics")
        d.set(preview, forKey: "preview")
        d.set(hold.rawValue, forKey: "hold")
        d.set(swipe.rawValue, forKey: "swipe")
        d.set(try? JSONEncoder().encode(shortcuts), forKey: "shortcuts")
    }

    /// Back to the original look, keeping typing choices and shortcuts.
    mutating func resetLook() {
        let fresh = Prefs()
        theme = fresh.theme; shape = fresh.shape; highContrast = fresh.highContrast
        height = fresh.height; font = fresh.font; numberRow = fresh.numberRow; hints = fresh.hints
        toolbarOn = fresh.toolbarOn; bottom = fresh.bottom; toolbar = fresh.toolbar
    }

    func expansion(of word: String) -> String? {
        shortcuts.first { $0.key.lowercased() == word.lowercased() }?.text
    }
}
