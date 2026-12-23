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
}

enum ThemeName: String, CaseIterable {
    case samsung, black, white, ocean, rose, forest, violet, sand

    var title: String {
        switch self {
        case .samsung: return "تلقائي"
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
        case .black, .ocean, .forest, .violet: return true
        case .white, .rose, .sand: return false
        }
    }

    func palette(dark: Bool) -> Palette {
        switch self {
        case .samsung:
            return dark
                ? Palette(background: 0x050506, key: 0x3A3A3E, special: 0x1D1D20, space: 0x4A4A4F, pressed: 0x6A6A72,
                          popup: 0x2C2C31, text: 0xF4F4F6, hint: 0xB4B4BC, accent: 0x7FA8FF)
                : ThemeName.white.palette(dark: false)
        case .black:
            return Palette(background: 0x000000, key: 0x1A1A1C, special: 0x0C0C0D, space: 0x232326, pressed: 0x4B4B52,
                           popup: 0x26262A, text: 0xFFFFFF, hint: 0x9C9CA4, accent: 0x7FA8FF)
        case .white:
            return Palette(background: 0xE9EAEE, key: 0xFFFFFF, special: 0xD3D5DB, space: 0xFFFFFF, pressed: 0xB9BCC5,
                           popup: 0xFFFFFF, text: 0x111113, hint: 0x65676F, accent: 0x1D4ED8)
        case .ocean:
            return Palette(background: 0x071B2E, key: 0x15385A, special: 0x0D2842, space: 0x1C4870, pressed: 0x3C73A6,
                           popup: 0x1B4468, text: 0xF1F8FF, hint: 0x9FC3E4, accent: 0x6FD3FF)
        case .rose:
            return Palette(background: 0xF7DCE4, key: 0xFFF6F8, special: 0xEFC2CF, space: 0xFFF6F8, pressed: 0xDF9BB0,
                           popup: 0xFFFFFF, text: 0x43101F, hint: 0x8A4A5D, accent: 0x9C1746)
        case .forest:
            return Palette(background: 0x0B1F17, key: 0x1D4233, special: 0x133024, space: 0x26523F, pressed: 0x3F7058,
                           popup: 0x24503D, text: 0xF0FBF5, hint: 0xA2CDB8, accent: 0x7BE0AC)
        case .violet:
            return Palette(background: 0x190F2E, key: 0x392660, special: 0x281A47, space: 0x463073, pressed: 0x7658B0,
                           popup: 0x432E70, text: 0xF8F4FF, hint: 0xC3B0E6, accent: 0xD0B0FF)
        case .sand:
            return Palette(background: 0xE8DCC6, key: 0xFFFAF0, special: 0xD6C4A3, space: 0xFFFAF0, pressed: 0xBFA777,
                           popup: 0xFFFFFF, text: 0x35260D, hint: 0x71592F, accent: 0x7A3E00)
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

enum KeySize: String, CaseIterable {
    case small, medium, large
    var title: String { self == .small ? "صغير" : (self == .medium ? "متوسط" : "كبير") }
    var scale: Double { self == .small ? 0.9 : (self == .medium ? 1 : 1.13) }
}
