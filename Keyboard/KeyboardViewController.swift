import UIKit

final class KeyboardViewController: UIInputViewController, KeyViewDelegate {
    private enum Tool: Int { case emoji, translate, clipboard, settings, dismiss }

    private let defaults = UserDefaults.standard
    private let store = ClipboardStore()
    private let grid = KeyGridView()
    private let popup = PopupView()
    private let toolbar = UIStackView()
    private let strip = TranslationStrip()
    private let suggestionBar = SuggestionBar()
    private var suggester: Suggester?
    private var toolsPinned = false
    private let haptic = UIImpactFeedbackGenerator(style: .light)
    private var heightConstraint: NSLayoutConstraint?
    private var panel: UIView?
    private var openTool: Tool?
    private weak var popupOwner: KeyView?

    private var language = Language.arabic
    private var page = Page.letters
    private var shift = ShiftState.off
    private var lastShiftTap = Date.distantPast
    private var lastSpaceTap = Date.distantPast

    private var clipTimer: Timer?
    private var translation: (source: String, wasSelection: Bool, result: String)?
    private var translationTask: URLSessionDataTask?

    private var arabicDigits: Bool { defaults.bool(forKey: "arabicDigits") }
    private var hapticsOn: Bool { defaults.bool(forKey: "haptics") }
    private var learning: Bool { defaults.bool(forKey: "learning") }
    private var isCompactHeight: Bool { traitCollection.verticalSizeClass == .compact }
    private var toolbarHeight: CGFloat { isCompactHeight ? 34 : 44 }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        defaults.register(defaults: ["arabicDigits": true, "haptics": true, "learning": true, "language": Language.arabic.rawValue])
        language = Language(rawValue: defaults.string(forKey: "language") ?? "") ?? .arabic
        view.backgroundColor = Theme.background
        view.semanticContentAttribute = .forceLeftToRight
        buildToolbar()
        strip.isHidden = true
        strip.onClose = { [weak self] in self?.closeTranslation() }
        strip.onApply = { [weak self] in self?.applyTranslation() }
        suggestionBar.isHidden = true
        suggestionBar.onPick = { [weak self] in self?.pickSuggestion($0) }
        suggestionBar.onShowTools = { [weak self] in
            self?.toolsPinned = true
            self?.suggestionBar.isHidden = true
        }
        [grid, toolbar, suggestionBar, strip, popup].forEach(view.addSubview)
        let height = view.heightAnchor.constraint(equalToConstant: 300)
        height.priority = UILayoutPriority(999)
        height.isActive = true
        heightConstraint = height
        render()
        loadSuggester()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        autoCapitalize()
        render()
        captureClipboard()
        clipTimer?.invalidate()
        clipTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.captureClipboard()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        clipTimer?.invalidate()
        clipTimer = nil
        suggester?.save()
        closeTranslation()
        closePanel()
        hidePopup()
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        let wanted: CGFloat = isCompactHeight ? 214 : 304
        if heightConstraint?.constant != wanted { heightConstraint?.constant = wanted }
        let width = view.bounds.width
        toolbar.frame = CGRect(x: 6, y: 0, width: width - 12, height: toolbarHeight)
        suggestionBar.frame = CGRect(x: 0, y: 0, width: width, height: toolbarHeight)
        strip.frame = CGRect(x: 0, y: 0, width: width, height: toolbarHeight)
        let body = CGRect(x: 2, y: toolbarHeight, width: width - 4,
                          height: max(view.bounds.height - toolbarHeight, 0))
        grid.frame = body
        panel?.frame = body
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        autoCapitalize()
        render()
        updateSuggestions()
    }

    // MARK: Suggestions

    private static var storage: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
    }

    /// Only the active language is kept in memory; keyboards have a tight memory limit.
    private func loadSuggester() {
        suggester?.save()
        suggester = nil
        suggestionBar.isHidden = true
        let wanted = language
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let file = Bundle(for: KeyboardViewController.self)
                .url(forResource: wanted == .arabic ? "ar" : "en", withExtension: "txt")
            let text = file.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
            let words = text.split(separator: "\n").map(String.init)
            let loaded = Suggester(language: wanted, words: words, storage: Self.storage)
            DispatchQueue.main.async {
                guard let self, self.language == wanted else { return }
                self.suggester = loaded
                self.updateSuggestions()
            }
        }
    }

    private var suggestionsAllowed: Bool {
        switch textDocumentProxy.keyboardType ?? .default {
        case .URL, .emailAddress, .numberPad, .phonePad, .decimalPad, .asciiCapableNumberPad: return false
        default: return textDocumentProxy.autocorrectionType != UITextAutocorrectionType.no
        }
    }

    private func updateSuggestions() {
        guard let suggester, suggestionsAllowed, !toolsPinned, panel == nil,
              (textDocumentProxy.selectedText ?? "").isEmpty else {
            suggestionBar.isHidden = true
            return
        }
        suggestionBar.show(suggester.suggestions(for: textDocumentProxy.documentContextBeforeInput ?? ""))
    }

    private func pickSuggestion(_ word: String) {
        if hapticsOn { haptic.impactOccurred() }
        let (current, previous) = Suggester.split(textDocumentProxy.documentContextBeforeInput ?? "")
        for _ in 0..<current.count { textDocumentProxy.deleteBackward() }
        textDocumentProxy.insertText(word + " ")
        if learning { suggester?.learn(word, after: previous) }
        afterCharacter()
        updateSuggestions()
    }

    /// Call before inserting a separator, while the finished word is still last in the text.
    private func learnCurrentWord() {
        guard learning, suggestionsAllowed else { return }
        let (current, previous) = Suggester.split(textDocumentProxy.documentContextBeforeInput ?? "")
        suggester?.learn(current, after: previous)
    }

    // MARK: Rendering

    private func render() {
        let type = textDocumentProxy.keyboardType ?? .default
        let context = LayoutContext(
            language: language, page: page, shift: shift, arabicDigits: arabicDigits,
            isURLField: type == .URL || type == .webSearch, returnLabel: returnLabel)
        grid.update(Layout.rows(context), shift: shift, delegate: self)
    }

    private var returnLabel: String {
        switch textDocumentProxy.returnKeyType ?? .default {
        case .go: return "Go"
        case .search, .google, .yahoo: return "Search"
        case .send: return "Send"
        case .next: return "Next"
        case .done: return "Done"
        case .join: return "Join"
        default: return ""
        }
    }

    private func autoCapitalize() {
        guard shift != .locked else { return }
        guard language == .english, textDocumentProxy.autocapitalizationType != UITextAutocapitalizationType.none else {
            shift = .off
            return
        }
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        let trimmed = before.trimmingCharacters(in: .whitespaces)
        let sentenceEnded = before.hasSuffix(" ") && (trimmed.last.map { ".!?".contains($0) } ?? false)
        shift = trimmed.isEmpty || trimmed.hasSuffix("\n") || sentenceEnded ? .once : .off
    }

    private func switchLanguage() {
        language = language.other
        defaults.set(language.rawValue, forKey: "language")
        page = .letters
        shift = .off
        autoCapitalize()
        render()
        loadSuggester()
    }

    // MARK: Toolbar and panels

    private func buildToolbar() {
        toolbar.distribution = .fillEqually
        toolbar.semanticContentAttribute = .forceLeftToRight
        let tools: [(Tool, String, String)] = [
            (.emoji, "face.smiling", "إيموجي"), (.translate, "character.bubble", "ترجمة"),
            (.clipboard, "doc.on.clipboard", "الحافظة"), (.settings, "gearshape", "الإعدادات"),
            (.dismiss, "keyboard.chevron.compact.down", "إخفاء")
        ]
        for (tool, symbol, name) in tools {
            let button = UIButton(type: .system)
            button.setImage(UIImage(systemName: symbol), for: .normal)
            button.tintColor = Theme.text
            button.accessibilityLabel = name
            button.tag = tool.rawValue
            button.addAction(UIAction { [weak self] _ in self?.tapped(tool) }, for: .touchUpInside)
            toolbar.addArrangedSubview(button)
        }
    }

    private func tapped(_ tool: Tool) {
        if hapticsOn { haptic.impactOccurred() }
        let wasOpen = openTool == tool
        closePanel()
        if wasOpen { return }
        switch tool {
        case .dismiss: dismissKeyboard()
        case .translate: startTranslation()
        case .clipboard:
            captureClipboard()
            let p = ClipboardPanel(store: store, hasAccess: hasFullAccess)
            p.onPick = { [weak self] in self?.textDocumentProxy.insertText($0) }
            open(p, tool)
        case .emoji:
            let p = EmojiPanel()
            p.onPick = { [weak self] in self?.textDocumentProxy.insertText($0) }
            p.onDelete = { [weak self] in self?.textDocumentProxy.deleteBackward() }
            open(p, tool)
        case .settings:
            open(SettingsPanel(rows: [
                ("أرقام عربية ١٢٣", arabicDigits, { [weak self] on in
                    self?.defaults.set(on, forKey: "arabicDigits")
                    self?.render()
                }),
                ("الاهتزاز عند الكتابة", hapticsOn, { [weak self] on in
                    self?.defaults.set(on, forKey: "haptics")
                }),
                ("تعلّم كلماتي (الإيقاف بيمسحها)", learning, { [weak self] on in
                    self?.defaults.set(on, forKey: "learning")
                    if !on { self?.forgetLearnedWords() }
                })
            ]), tool)
        }
    }

    private func forgetLearnedWords() {
        suggester?.forget()
        for l in [Language.arabic, .english] {
            if let url = Self.storage?.appendingPathComponent("learned-\(l.rawValue).json") {
                try? FileManager.default.removeItem(at: url)
            }
        }
    }

    private func open(_ newPanel: UIView, _ tool: Tool) {
        panel = newPanel
        openTool = tool
        suggestionBar.isHidden = true
        view.insertSubview(newPanel, aboveSubview: grid)
        for case let b as UIButton in toolbar.arrangedSubviews where b.tag == tool.rawValue {
            b.tintColor = Theme.accent
        }
        view.setNeedsLayout()
    }

    private func closePanel() {
        panel?.removeFromSuperview()
        panel = nil
        openTool = nil
        toolbar.arrangedSubviews.forEach { $0.tintColor = Theme.text }
    }

    // MARK: Clipboard

    private func captureClipboard() {
        guard hasFullAccess else { return }
        // changeCount never shows the iOS paste prompt; reading the text can, so read only on change.
        let count = UIPasteboard.general.changeCount
        guard count != defaults.integer(forKey: "pasteboardCount") else { return }
        defaults.set(count, forKey: "pasteboardCount")
        guard UIPasteboard.general.hasStrings, let text = UIPasteboard.general.string else { return }
        store.add(text)
        (panel as? ClipboardPanel)?.reload()
    }

    // MARK: Translation

    private func startTranslation() {
        closeTranslation()
        guard hasFullAccess else {
            strip.show("فعّل «السماح بالوصول الكامل» عشان الترجمة", canApply: false)
            return
        }
        let selection = textDocumentProxy.selectedText ?? ""
        let raw = selection.isEmpty ? (textDocumentProxy.documentContextBeforeInput ?? "") : selection
        let source = selection.isEmpty
            ? (raw.components(separatedBy: "\n").last ?? "").trimmingCharacters(in: .whitespaces)
            : raw
        guard !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            strip.show("اكتب جملة الأول وبعدها اضغط ترجمة", canApply: false)
            return
        }
        guard source.utf8.count <= Translator.maxBytes, let url = Translator.requestURL(for: source) else {
            strip.show("النص طويل، حدّد جزء أصغر", canApply: false)
            return
        }
        strip.show("جاري الترجمة…", canApply: false)
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        let task = URLSession.shared.dataTask(with: request) { [weak self] data, _, error in
            if (error as? URLError)?.code == .cancelled { return }
            let outcome = data.map(Translator.parse)
                ?? .failure(Translator.Failure(message: "مفيش اتصال بالإنترنت"))
            DispatchQueue.main.async {
                guard let self, self.translationTask != nil else { return }
                switch outcome {
                case .success(let text):
                    self.translation = (source, !selection.isEmpty, text)
                    self.strip.show(text, canApply: true)
                case .failure(let failure):
                    self.strip.show(failure.message, canApply: false)
                }
            }
        }
        translationTask = task
        task.resume()
    }

    private func applyTranslation() {
        guard let t = translation else { return }
        if t.wasSelection {
            guard textDocumentProxy.selectedText == t.source else { return textChanged() }
        } else {
            let before = textDocumentProxy.documentContextBeforeInput ?? ""
            let trailing = before.reversed().prefix { $0 == " " }.count
            guard before.dropLast(trailing).hasSuffix(t.source) else { return textChanged() }
            for _ in 0..<(t.source.count + trailing) { textDocumentProxy.deleteBackward() }
        }
        textDocumentProxy.insertText(t.result)
        closeTranslation()
    }

    private func textChanged() {
        translation = nil
        strip.show("النص اتغير، اضغط ترجمة تاني", canApply: false)
    }

    private func closeTranslation() {
        translationTask?.cancel()
        translationTask = nil
        translation = nil
        strip.isHidden = true
    }

    // MARK: KeyViewDelegate

    func keyDown(_ view: KeyView) {
        if hapticsOn { haptic.impactOccurred() }
    }

    func keyCommit(_ view: KeyView, option: String?) {
        toolsPinned = false
        defer { updateSuggestions() }
        if let option {
            if option.first?.isLetter != true { learnCurrentWord() }
            textDocumentProxy.insertText(option)
            afterCharacter()
            return
        }
        switch view.key.action {
        case .text(let s):
            if s.first?.isLetter != true && s != "'" { learnCurrentWord() }
            textDocumentProxy.insertText(s)
            afterCharacter()
        case .delete: textDocumentProxy.deleteBackward()
        case .enter: learnCurrentWord(); textDocumentProxy.insertText("\n")
        case .space: insertSpace()
        case .shift: tapShift()
        case .symbols: page = .symbols1; render()
        case .letters: page = .letters; render()
        case .nextSymbols: page = page == .symbols1 ? .symbols2 : .symbols1; render()
        case .globe: switchLanguage()
        case .gap: break
        }
    }

    private func afterCharacter() {
        if shift == .once { shift = .off; render() }
    }

    private func insertSpace() {
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        let quick = Date().timeIntervalSince(lastSpaceTap) < 0.35
        if quick, before.hasSuffix(" "), let c = before.dropLast().last, c.isLetter || c.isNumber {
            textDocumentProxy.deleteBackward()
            textDocumentProxy.insertText(". ")
            lastSpaceTap = .distantPast
        } else {
            learnCurrentWord()
            textDocumentProxy.insertText(" ")
            lastSpaceTap = Date()
        }
        if page != .letters { page = .letters; render() }
    }

    private func tapShift() {
        let double = Date().timeIntervalSince(lastShiftTap) < 0.35
        lastShiftTap = Date()
        shift = double ? .locked : (shift == .off ? .once : .off)
        render()
    }

    func keyLongPress(_ keyView: KeyView) {
        if keyView.key.action == .globe {
            advanceToNextInputMode()
            return
        }
        let frame = grid.convert(keyView.frame, to: view)
        let onRight = frame.midX > view.bounds.midX
        // Keep the printed symbol directly above the finger on both halves of the keyboard.
        let options = onRight ? keyView.key.popupOptions.reversed() : keyView.key.popupOptions
        let room = onRight ? frame.maxX - 4 : view.bounds.width - frame.minX - 4
        let width = min(max(40, frame.width), room / CGFloat(options.count)) * CGFloat(options.count)
        let x = onRight ? frame.maxX - width : frame.minX
        popup.show(options, selected: onRight ? options.count - 1 : 0, highlight: true, fontSize: 21,
                   frame: CGRect(x: x, y: max(frame.minY - 50, 0), width: width, height: 48))
        popupOwner = keyView
    }

    func keyPopupMoved(_ keyView: KeyView, x: CGFloat) {
        guard popupOwner === keyView else { return }
        popup.select(atX: grid.convert(CGPoint(x: x, y: 0), to: popup).x)
    }

    func popupSelection(for keyView: KeyView) -> String? {
        guard popupOwner === keyView, popup.options.indices.contains(popup.selected) else { return nil }
        return popup.options[popup.selected]
    }

    func keyEnded(_ keyView: KeyView) {
        if popupOwner === keyView { hidePopup() }
    }

    private func hidePopup() {
        popup.isHidden = true
        popupOwner = nil
    }

    private static let swipeThreshold: CGFloat = 36

    func spaceSwipe(_ keyView: KeyView, dx: CGFloat) {
        let target = abs(dx) >= Self.swipeThreshold ? language.other : language
        let space = grid.convert(keyView.frame, to: view)
        let width: CGFloat = 176
        popup.show(["‹     \(target.spaceLabel)     ›"], selected: 0, highlight: false, fontSize: 16,
                   frame: CGRect(x: space.midX - width / 2, y: space.minY - 56, width: width, height: 52))
        popupOwner = keyView
    }

    func spaceSwipeEnded(_ keyView: KeyView, dx: CGFloat) {
        if abs(dx) >= Self.swipeThreshold { switchLanguage() }
    }

    func cursorMoved(by steps: Int) {
        // Offsets are logical, so dragging right in Arabic text means moving backwards.
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        let after = textDocumentProxy.documentContextAfterInput ?? ""
        let nearby = String(before.suffix(12)) + String(after.prefix(12))
        textDocumentProxy.adjustTextPosition(byCharacterOffset: Translator.isArabic(nearby) ? -steps : steps)
    }
}
