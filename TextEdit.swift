import Foundation

enum TextEdit {
    /// The smallest change at the end of the text that turns `old` into `new`.
    static func diff(from old: String, to new: String) -> (delete: Int, insert: String) {
        let a = Array(old), b = Array(new)
        var same = 0
        while same < min(a.count, b.count), a[same] == b[same] { same += 1 }
        return (a.count - same, String(b[same...]))
    }

    /// Apps may show a keyboard only the last part of the text, so compare the part both sides have.
    static func ends(_ context: String, with written: String) -> Bool {
        written.isEmpty || context.hasSuffix(written) || (!context.isEmpty && written.hasSuffix(context))
    }

    /// False inside things like name@site or www.page, which must not be "corrected".
    static func isPlainWord(_ word: String, in context: String) -> Bool {
        guard !word.isEmpty, let before = context.dropLast(word.count).last else { return !word.isEmpty }
        return before.isWhitespace || "([{\"«“'،؛".contains(before)
    }

    static let fixTriggers: Set<Character> = [" ", ".", ",", "!", "?", "؟", "،", "؛", ":", ";", ")"]
}
