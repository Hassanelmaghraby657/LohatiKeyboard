import UIKit

final class KeyboardViewController: UIInputViewController, KeyViewDelegate {
    private let defaults = UserDefaults.standard
    private let store = ClipboardStore()
    private let grid = KeyGridView()
    private let popup = PopupView()
    private let toolbar = UIStackView()
    private let composeBar = ComposeBar()
    private let emojiStrip = EmojiStrip()
    private var catalog: EmojiCatalog?
    private lazy var stickers = StickerStore()
    private lazy var emojiMemory = EmojiMemory(defaults: defaults)
    private var fieldType: UIKeyboardType?
    private let suggestionBar = SuggestionBar()
    private let offerBar = OfferBar()
    private var offer: ClipOffer?
    /// The pasteboard change this keyboard already read, so one change is never read twice.
    private var readCount: Int?
    private var suggester: Suggester?
    private lazy var personal = PersonalStore(directory: Self.storage)
    private var tracker = PersonalTracker()
    /// The entries of the bar that came from `personal`.
    private var personalShown: [String] = []
    private var toolsPinned = false
    private let haptic = UIImpactFeedbackGenerator(style: .light)
    private var heightConstraint: NSLayoutConstraint?
    private var panel: PanelContainer?
    private var openTool: Tool?
    private weak var popupOwner: KeyView?

    private var language = Language.arabic
    private var page = Page.letters
    private var shift = ShiftState.off
    private var lastShiftTap = Date.distantPast
    private var lastSpaceTap = Date.distantPast

    private var clipTimer: Timer?
    private lazy var prefs = Prefs(from: defaults)

    /// While composing, keys type into `draft` instead of the app's text field.
    private enum Composing: Equatable { case translation, emojiSearch, shortcutKey, shortcutText(key: String), personal(editing: String?) }
    private var composing: Composing?
    private var draft = ""
    private let translator = LiveTranslator()
    /// What the keyboard itself has written into the message, so only that part is ever replaced.
    private var written = ""
    private var translated = ""
    private var translationStatus = ""
    private var afterTranslation: (() -> Void)?
    private var lastWrite = Date.distantPast
    /// The latest automatic replacement; the next delete undoes it.
    private var lastFix: (original: String, inserted: String)?

    private var isCompactHeight: Bool { traitCollection.verticalSizeClass == .compact }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        language = Language(rawValue: defaults.string(forKey: "language") ?? "") ?? .arabic
        view.semanticContentAttribute = .forceLeftToRight
        applyTheme()
        composeBar.isHidden = true
        composeBar.onClose = { [weak self] in self?.composeClosed() }
        composeBar.onAction = { [weak self] in self?.composeAction() }
        emojiStrip.isHidden = true
        emojiStrip.onPick = { [weak self] in self?.pickFoundEmoji($0) }
        suggestionBar.isHidden = true
        suggestionBar.onPick = { [weak self] in self?.pickSuggestion($0) }
        suggestionBar.onHold = { [weak self] in self?.removePersonal($0) }
        suggestionBar.onShowTools = { [weak self] in
            self?.toolsPinned = true
            self?.suggestionBar.isHidden = true
            self?.toolbar.isHidden = false
        }
        offerBar.isHidden = true
        offerBar.onPick = { [weak self] in self?.pickOffer($0) }
        offerBar.onClose = { [weak self] in self?.finishOffer() }
        offerBar.onShowTools = { [weak self] in
            self?.toolsPinned = true
            self?.updateSuggestions()
        }
        [grid, toolbar, suggestionBar, offerBar, emojiStrip, composeBar, popup].forEach(view.addSubview)
        let height = view.heightAnchor.constraint(equalToConstant: 300)
        height.priority = UILayoutPriority(999)
        height.isActive = true
        heightConstraint = height
        render()
        loadSuggester()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        fieldType = nil
        adaptToField()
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
        learnPersonal(tracker.finish())
        endComposing()
        closePanel()
        hidePopup()
        catalog = nil
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        let compose: CGFloat = composing == nil ? 0 : ComposeBar.height
        let bar = barHeight
        let rowHeight: CGFloat = isCompactHeight ? 36 : 52 * CGFloat(prefs.height)
        var wanted = compose + bar + (rowHeight * (prefs.numberRow ? 5 : 4)).rounded()
        // Settings need room to scroll comfortably.
        if openTool == .settings && !isCompactHeight { wanted = max(wanted, 380) }
        if heightConstraint?.constant != wanted { heightConstraint?.constant = wanted }
        let width = view.bounds.width
        composeBar.frame = CGRect(x: 0, y: 0, width: width, height: ComposeBar.height)
        toolbar.frame = CGRect(x: 6, y: compose, width: width - 12, height: bar)
        suggestionBar.frame = CGRect(x: 0, y: compose, width: width, height: bar)
        offerBar.frame = suggestionBar.frame
        emojiStrip.frame = suggestionBar.frame
        let body = CGRect(x: 2, y: compose + bar, width: width - 4,
                          height: max(view.bounds.height - compose - bar, 0))
        grid.frame = body
        panel?.frame = body
    }

    private var barHeight: CGFloat {
        if composing == .emojiSearch { return 46 }
        let used = prefs.toolbarOn || prefs.predictive || prefs.emojiHints || toolsPinned || !offerBar.isHidden || !personalShown.isEmpty
        return used ? (isCompactHeight ? 34 : 44) : 0
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        noticeSentMessage()
        adaptToField()
        autoCapitalize()
        render()
        trackPersonal(typed: false)
        updateSuggestions()
    }

    // MARK: Field type

    private var isNumericField: Bool {
        switch fieldType ?? .default {
        case .numberPad, .phonePad, .decimalPad, .asciiCapableNumberPad: return true
        default: return false
        }
    }
    /// Addresses need Latin letters and digits whatever the usual language is.
    private var isAddressField: Bool { fieldType == .emailAddress || fieldType == .URL }

    private func adaptToField() {
        let type = textDocumentProxy.keyboardType ?? .default
        guard composing == nil, type != fieldType else { return }
        fieldType = type
        page = isNumericField ? .numeric : (type == .numbersAndPunctuation ? .symbols1 : .letters)
        let saved = Language(rawValue: defaults.string(forKey: "language") ?? "") ?? .arabic
        let wanted = isAddressField ? .english : saved
        if wanted != language {
            language = wanted
            shift = .off
            loadSuggester()
        }
    }

    // MARK: Text target

    private var context: String {
        composing == nil ? (textDocumentProxy.documentContextBeforeInput ?? "") : draft
    }

    private func insert(_ text: String) {
        guard composing != nil else { return textDocumentProxy.insertText(text) }
        draft += text
        draftChanged()
    }

    private func erase(_ count: Int = 1) {
        guard composing != nil else {
            for _ in 0..<count { textDocumentProxy.deleteBackward() }
            return
        }
        draft.removeLast(min(count, draft.count))
        draftChanged()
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
        if composing != nil { return true }
        switch textDocumentProxy.keyboardType ?? .default {
        case .URL, .emailAddress, .numberPad, .phonePad, .decimalPad, .asciiCapableNumberPad: return false
        default: return textDocumentProxy.autocorrectionType != UITextAutocorrectionType.no
        }
    }

    private func updateSuggestions() {
        toolbar.isHidden = !(prefs.toolbarOn || toolsPinned)
        let offering = canShowOffer
        if offerBar.isHidden == offering {
            offerBar.isHidden = !offering
            view.setNeedsLayout()
        }
        if offering {
            suggestionBar.isHidden = true
            return
        }
        if composing == .emojiSearch {
            suggestionBar.isHidden = true
            return
        }
        let busy = composing == nil && !(textDocumentProxy.selectedText ?? "").isEmpty
        guard !toolsPinned, panel == nil else {
            suggestionBar.isHidden = true
            return
        }
        var words: [String] = []
        let own = busy ? [] : personalMatches()
        if own.isEmpty != personalShown.isEmpty { view.setNeedsLayout() }
        personalShown = own
        if suggestionsAllowed && !busy {
            let text = context
            if prefs.predictive { words = suggester?.suggestions(for: text) ?? [] }
            if prefs.emojiHints {
                let (current, previous) = Suggester.split(text)
                if let emoji = EmojiHints.match(current.isEmpty ? previous : current) {
                    words = Array(words.prefix(2)) + [emoji]
                }
            }
        }
        words = Array((own + words.filter { !own.contains($0) }).prefix(3))
        suggestionBar.show(words, stays: !prefs.toolbarOn && barHeight > 0, wide: !own.isEmpty)
    }

    // MARK: Personal entries

    /// Never in secure fields; the boxes above the keys have their own text.
    private var personalAllowed: Bool {
        composing == nil && textDocumentProxy.isSecureTextEntry != true
    }

    private func personalMatches() -> [String] {
        guard personalAllowed else { return [] }
        let isEmail = textDocumentProxy.keyboardType == .emailAddress
        return personal.matches(PersonalText.token(in: context), minimum: isEmail ? 1 : 2,
                                limit: suggestionsAllowed ? 2 : 3)
    }

    private func trackPersonal(typed: Bool) {
        guard personalAllowed else { return }
        learnPersonal(tracker.update(token: PersonalText.token(in: context), typed: typed))
    }

    private func learnPersonal(_ value: String?) {
        guard let value, prefs.learning else { return }
        personal.used(value)
    }

    private func pickPersonal(_ value: String) {
        erase(PersonalText.token(in: context).count)
        insert(value)
        _ = tracker.finish()
        personal.used(value)
        afterCharacter()
        updateSuggestions()
    }

    private func removePersonal(_ value: String) {
        guard personalShown.contains(value) else { return }
        haptic.impactOccurred()
        personal.remove(value)
        updateSuggestions()
    }

    private func pickSuggestion(_ word: String) {
        if prefs.haptics { haptic.impactOccurred() }
        lastFix = nil
        if personalShown.contains(word) { return pickPersonal(word) }
        let (current, previous) = Suggester.split(context)
        if EmojiHints.isEmoji(word) {
            insert((current.isEmpty ? "" : " ") + word)
            emojiMemory.used(word)
        } else {
            erase(current.count)
            insert(word + " ")
            if prefs.learning { suggester?.learn(word, after: previous) }
        }
        afterCharacter()
        updateSuggestions()
    }

    /// Runs when a word is complete, before the character that ends it is inserted.
    private func finishWord(before separator: String) {
        lastFix = nil
        let text = context
        let (word, previous) = Suggester.split(text)
        guard !word.isEmpty, suggestionsAllowed, !isPlainEntry else { return }
        var final = word
        if let mark = separator.first, TextEdit.fixTriggers.contains(mark), TextEdit.isPlainWord(word, in: text) {
            let expansion = isWritingShortcut ? nil : prefs.expansion(of: word)
            let fix = expansion ?? (prefs.autoReplace ? suggester?.autocorrection(for: word) : nil)
            if let fix, fix != word {
                erase(word.count)
                insert(fix)
                lastFix = (word, fix + separator)
                if expansion != nil { return }
                final = fix
            }
        }
        if prefs.learning { suggester?.learn(final, after: previous) }
    }

    /// Short entries that must stay exactly as typed.
    private var isPlainEntry: Bool { composing == .shortcutKey || composing == .emojiSearch || isWritingPersonal }

    private var isWritingPersonal: Bool {
        if case .personal = composing { return true }
        return false
    }

    private var isWritingShortcut: Bool {
        if case .shortcutText = composing { return true }
        return false
    }

    /// Deleting right after an automatic replacement brings the typed word back.
    private func undoFix() -> Bool {
        guard let fix = lastFix else { return false }
        lastFix = nil
        guard context.hasSuffix(fix.inserted) else { return false }
        erase(fix.inserted.count)
        insert(fix.original)
        suggester?.accept(fix.original)
        return true
    }

    // MARK: Rendering

    private func render() {
        let type = textDocumentProxy.keyboardType ?? .default
        var bottom = prefs.bottom
        // iOS requires a way to reach other keyboards when it shows no globe of its own.
        if needsInputModeSwitchKey && !bottom.contains(.globe) && !(prefs.toolbarOn && prefs.toolbar.contains(.globe)) { bottom[0] = .globe }
        let context = LayoutContext(
            language: language, page: page, shift: shift, arabicDigits: prefs.arabicDigits && (composing != nil || !(isNumericField || isAddressField)),
            isURLField: composing == nil && (type == .URL || type == .webSearch), returnLabel: returnLabel,
            bottom: bottom, isEmailField: composing == nil && type == .emailAddress,
            numericExtra: type == .decimalPad ? "." : (type == .phonePad ? "+" : nil), numberRow: prefs.numberRow, hints: prefs.hints)
        grid.update(Layout.rows(context), shift: shift, delegate: self)
    }

    private var returnLabel: String {
        if composing == .shortcutKey { return "Next" }
        if isWritingShortcut || isWritingPersonal { return "Save" }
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
        guard language == .english, !isPlainEntry, composing != nil || !isAddressField,
              composing != nil || textDocumentProxy.autocapitalizationType != UITextAutocapitalizationType.none else {
            shift = .off
            return
        }
        let before = context
        let trimmed = before.trimmingCharacters(in: .whitespaces)
        let sentenceEnded = before.hasSuffix(" ") && (trimmed.last.map { ".!?".contains($0) } ?? false)
        shift = trimmed.isEmpty || trimmed.hasSuffix("\n") || sentenceEnded ? .once : .off
    }

    private func switchLanguage() {
        language = language.other
        if !isAddressField || composing != nil { defaults.set(language.rawValue, forKey: "language") }
        page = .letters
        shift = .off
        autoCapitalize()
        render()
        loadSuggester()
    }

    // MARK: Toolbar and panels

    private func applyTheme() {
        Theme.name = prefs.theme
        Theme.shape = prefs.shape
        Theme.highContrast = prefs.highContrast
        Theme.fontScale = CGFloat(prefs.font)
        Theme.holdDelay = prefs.hold.seconds
        view.backgroundColor = Theme.background
        switch prefs.highContrast ? true : prefs.theme.isDark {
        case .some(true): view.overrideUserInterfaceStyle = .dark
        case .some(false): view.overrideUserInterfaceStyle = .light
        case .none: view.overrideUserInterfaceStyle = .unspecified
        }
        suggestionBar.restyle()
        offerBar.restyle()
        buildToolbar()
        showDraft()
    }

    private func buildToolbar() {
        toolbar.arrangedSubviews.forEach { $0.removeFromSuperview() }
        toolbar.distribution = .fillEqually
        toolbar.semanticContentAttribute = .forceLeftToRight
        for tool in prefs.toolbar {
            let button = UIButton(type: .system)
            button.setImage(tool.symbol.flatMap { UIImage(systemName: $0) }, for: .normal)
            let active = openTool == tool || (tool == .translate && composing == .translation)
            button.tintColor = active ? Theme.accent : Theme.text
            button.accessibilityLabel = tool.title
            button.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                if self.prefs.haptics { self.haptic.impactOccurred() }
                self.run(tool)
            }, for: .touchUpInside)
            if tool == .globe {
                button.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(globeHeld(_:))))
            }
            toolbar.addArrangedSubview(button)
        }
    }

    @objc private func globeHeld(_ gesture: UILongPressGestureRecognizer) {
        if gesture.state == .began { advanceToNextInputMode() }
    }

    private func run(_ tool: Tool) {
        let wasOpen = openTool == tool
        closePanel()
        if wasOpen { return }
        switch tool {
        case .dismiss: dismissKeyboard()
        case .globe: switchLanguage()
        case .translate: composing == .translation ? composeClosed() : startTranslation()
        case .clipboard:
            captureClipboard()
            let p = ClipboardPanel(store: store, hasAccess: hasFullAccess)
            p.onPick = { [weak self] in self?.insert($0) }
            open(p, tool, trailingTitle: "مسح غير المثبت") { [weak self, weak p] in
                self?.store.clearUnpinned()
                p?.reload()
            }
        case .emoji:
            let p = EmojiPanel(catalog: loadedCatalog(), memory: emojiMemory, stickers: stickers, hasAccess: hasFullAccess)
            p.onPick = { [weak self] in
                self?.insert($0)
                self?.emojiMemory.used($0)
            }
            p.onSearch = { [weak self] in
                self?.closePanel()
                self?.endComposing()
                self?.startComposing(.emojiSearch)
            }
            open(p, tool, trailingSymbol: "delete.left", repeats: true) { [weak self] in
                self?.erase()
            }
        case .settings: openSettings(.main)
        case .comma, .dot: break    // Typed as ordinary keys.
        }
    }

    private func loadedCatalog() -> EmojiCatalog {
        if let catalog { return catalog }
        let file = Bundle(for: KeyboardViewController.self).url(forResource: "emoji", withExtension: "txt")
        let text = file.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        let system = ProcessInfo.processInfo.operatingSystemVersion
        let made = EmojiCatalog(text: text, newest: EmojiCatalog.newest(major: system.majorVersion, minor: system.minorVersion))
        catalog = made
        return made
    }

    private func pickFoundEmoji(_ emoji: String) {
        if prefs.haptics { haptic.impactOccurred() }
        // The box holds the search, so the emoji goes straight to the message.
        textDocumentProxy.insertText(emoji)
        emojiMemory.used(emoji)
    }

    private func showFoundEmoji() {
        let query = draft.trimmingCharacters(in: .whitespaces)
        let found = query.isEmpty ? emojiMemory.recent : loadedCatalog().search(query).map(emojiMemory.shown)
        emojiStrip.show(found, message: query.isEmpty ? "اكتب بالعربي أو الإنجليزي" : "مفيش إيموجي بالكلمة دي")
    }

    private func openSettings(_ page: SettingsPage, at offset: CGPoint = .zero) {
        endComposing()
        let p = SettingsPanel(prefs: prefs, page: page, personal: personal.visible)
        p.onOpen = { [weak self] in self?.openSettings($0) }
        p.onAddShortcut = { [weak self] in
            self?.closePanel()
            self?.startComposing(.shortcutKey)
        }
        p.onEditPersonal = { [weak self] value in
            guard let self else { return }
            self.closePanel()
            self.startComposing(.personal(editing: value))
            guard let value else { return }
            self.draft = value
            self.showDraft()
        }
        p.onRemovePersonal = { [weak self, weak p] value in
            self?.personal.remove(value)
            self?.openSettings(page, at: p?.scrollOffset ?? .zero)
        }
        p.onChange = { [weak self, weak p] prefs, redraw in
            guard let self else { return }
            self.apply(prefs)
            if redraw { self.openSettings(page, at: p?.scrollOffset ?? .zero) }
        }
        closePanel()
        open(p, .settings, onTrailing: nil)
        view.layoutIfNeeded()
        p.scrollOffset = offset
    }

    private func apply(_ new: Prefs) {
        if prefs.learning && !new.learning { forgetLearnedWords() }
        prefs = new
        new.save(to: defaults)
        if !new.clipOffers { setOffer(nil) }
        applyTheme()
        render()
        view.setNeedsLayout()
    }

    private func forgetLearnedWords() {
        suggester?.forget()
        _ = tracker.finish()
        personal.forgetLearned()
        for l in [Language.arabic, .english] {
            if let url = Self.storage?.appendingPathComponent("learned-\(l.rawValue).json") {
                try? FileManager.default.removeItem(at: url)
            }
        }
    }

    private func open(_ content: UIView, _ tool: Tool, trailingTitle: String? = nil, trailingSymbol: String? = nil,
                      repeats: Bool = false, onTrailing: (() -> Void)?) {
        hidePopup()
        let container = PanelContainer(
            content: content, backTitle: language == .arabic ? "أ ب ج" : "ABC",
            onBack: { [weak self] in
                self?.closePanel()
                self?.updateSuggestions()
            },
            trailingTitle: trailingTitle, trailingSymbol: trailingSymbol, repeats: repeats, onTrailing: onTrailing)
        panel = container
        openTool = tool
        suggestionBar.isHidden = true
        offerBar.isHidden = true
        view.insertSubview(container, aboveSubview: grid)
        buildToolbar()
        view.setNeedsLayout()
    }

    private func closePanel() {
        guard panel != nil else { return }
        panel?.removeFromSuperview()
        panel = nil
        openTool = nil
        buildToolbar()
        view.setNeedsLayout()
    }

    // MARK: Clipboard

    private func captureClipboard() {
        guard hasFullAccess else { return }
        // changeCount never shows the iOS paste prompt; reading the text can, so read only on change.
        let count = UIPasteboard.general.changeCount
        let isNew = count != defaults.integer(forKey: "pasteboardCount")
        if isNew {
            defaults.set(count, forKey: "pasteboardCount")
            defaults.set(Date().timeIntervalSince1970, forKey: "clipSeenAt")
            defaults.set(false, forKey: "clipDone")
        }
        let age = Date().timeIntervalSince1970 - defaults.double(forKey: "clipSeenAt")
        let isFresh = age >= 0 && age < ClipOffer.lifetime && !defaults.bool(forKey: "clipDone")
        if !isFresh { setOffer(nil) }
        // iOS may start a new keyboard for each app. A copy another one saw is read again while it is
        // fresh, so that a code never has to be saved to disk.
        guard isNew || (isFresh && prefs.clipOffers && offer == nil), readCount != count else { return }
        readCount = count
        guard UIPasteboard.general.hasStrings, let text = UIPasteboard.general.string else {
            setOffer(nil)
            return
        }
        let code = CodeFinder.code(in: text)
        // Messages with a one-time code stay out of the history.
        if isNew && code == nil {
            store.add(text)
            (panel?.content as? ClipboardPanel)?.reload()
        }
        setOffer(prefs.clipOffers ? ClipOffer(copied: text, code: code) : nil)
    }

    private func setOffer(_ new: ClipOffer?) {
        guard new != offer else { return }
        offer = new
        offerBar.show(new)
        updateSuggestions()
    }

    /// A code stays until it is used; copied text gives way to suggestions while a word is being typed.
    private var canShowOffer: Bool {
        guard let offer, composing == nil, panel == nil, !toolsPinned else { return false }
        return offer.code != nil || PersonalText.token(in: context).isEmpty
    }

    private func pickOffer(_ text: String) {
        if prefs.haptics { haptic.impactOccurred() }
        lastFix = nil
        textDocumentProxy.insertText(text)
        afterCharacter()
        finishOffer()
    }

    private func finishOffer() {
        defaults.set(true, forKey: "clipDone")
        setOffer(nil)
    }

    // MARK: Composing

    private func startComposing(_ mode: Composing) {
        translator.cancel()
        composing = mode
        draft = ""
        written = ""
        translated = ""
        translationStatus = ""
        afterTranslation = nil
        emojiStrip.isHidden = mode != .emojiSearch
        lastFix = nil
        composeBar.isHidden = false
        page = .letters
        shift = .off
        autoCapitalize()
        render()
        buildToolbar()
        showDraft()
        updateSuggestions()
        view.setNeedsLayout()
    }

    private func endComposing() {
        guard composing != nil else { return }
        translator.cancel()
        composing = nil
        draft = ""
        written = ""
        translated = ""
        translationStatus = ""
        afterTranslation = nil
        lastFix = nil
        composeBar.isHidden = true
        emojiStrip.isHidden = true
        fieldType = nil
        adaptToField()
        autoCapitalize()
        render()
        buildToolbar()
        updateSuggestions()
        view.setNeedsLayout()
    }

    private func showDraft() {
        switch composing {
        case .none: break
        case .some(.translation):
            composeBar.show(draft: draft, placeholder: "اكتب هنا، والترجمة تنزل في الرسالة",
                            status: translationStatus.isEmpty ? "ترجمة فورية" : translationStatus,
                            action: draft.isEmpty ? nil : "الأصل")
        case .some(.emojiSearch):
            composeBar.show(draft: draft, placeholder: "مثال: قهوة", status: "بحث في الإيموجي", action: nil)
            showFoundEmoji()
        case .some(.shortcutKey):
            composeBar.show(draft: draft, placeholder: "مثال: سع", status: "١ من ٢: اكتب الاختصار", action: "التالي")
        case .some(.shortcutText(let key)):
            composeBar.show(draft: draft, placeholder: "مثال: السلام عليكم", status: "٢ من ٢: النص الكامل بدل \(key)", action: "حفظ")
        case .some(.personal(let old)):
            composeBar.show(draft: draft, placeholder: "إيميل أو رقم أو نص", status: old == nil ? "إضافة لبياناتي" : "تعديل", action: "حفظ")
        }
    }

    private func draftChanged() {
        if composing == .translation {
            afterTranslation = nil
            translateDraft(immediately: false)
        }
        showDraft()
    }

    private func composeClosed() {
        guard composing == .translation else {
            let wasSearch = composing == .emojiSearch
            let page: SettingsPage = isWritingPersonal ? .personal : .shortcuts
            endComposing()
            if wasSearch { run(.emoji) } else { openSettings(page) }
            return
        }
        // Closing right after the last letter still delivers its translation; a second tap closes at once.
        if afterTranslation != nil { endComposing() } else { whenTranslated { [weak self] in self?.endComposing() } }
    }

    private func composeAction() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        switch composing {
        case .none: break
        case .some(.emojiSearch):
            if let first = emojiStrip.emoji.first { pickFoundEmoji(first) }
        case .some(.translation):
            // Put the typed text itself into the message.
            translator.cancel()
            if writeToMessage(draft) { endComposing() }
        case .some(.shortcutKey):
            guard !text.isEmpty, text.allSatisfy(\.isLetter) else {
                composeBar.show(draft: draft, placeholder: "مثال: سع", status: "حروف بس، من غير مسافات أو أرقام", action: "التالي")
                return
            }
            startComposing(.shortcutText(key: text))
        case .some(.shortcutText(let key)):
            guard !text.isEmpty else { return }
            var next = prefs
            next.shortcuts.removeAll { $0.key.lowercased() == key.lowercased() }
            next.shortcuts.insert(Shortcut(key: key, text: text), at: 0)
            endComposing()
            apply(next)
            openSettings(.shortcuts)
        case .some(.personal(let old)):
            guard !text.isEmpty, text.count <= 200 else { return }
            personal.set(PersonalText.complete(text) ?? text, replacing: old)
            endComposing()
            openSettings(.personal)
        }
    }

    // MARK: Live translation

    private func startTranslation() {
        let proxy = textDocumentProxy
        let selection = proxy.selectedText ?? ""
        let line = (proxy.documentContextBeforeInput ?? "").components(separatedBy: "\n").last ?? ""
        startComposing(.translation)
        translator.recheckDevice()
        // Text already in the message moves into the box, and its translation takes its place.
        let existing = selection.isEmpty ? String(line.drop { $0.isWhitespace }) : selection
        guard !existing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        draft = existing
        written = selection.isEmpty ? existing : ""    // Inserting replaces a selection by itself.
        translateDraft(immediately: true)
        showDraft()
        updateSuggestions()
    }

    private var draftToTranslate: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func translateDraft(immediately: Bool) {
        let source = draftToTranslate
        guard !source.isEmpty else {
            translator.cancel()
            translated = ""
            translationStatus = ""
            _ = writeToMessage("")
            return
        }
        guard source != translated else { return }
        translator.submit(source, immediately: immediately, allowOnline: prefs.onlineTranslate) { [weak self] outcome in
            self?.translationArrived(outcome, for: source)
        }
    }

    private func translationArrived(_ outcome: LiveTranslator.Outcome, for source: String) {
        guard composing == .translation, source == draftToTranslate else { return }
        let next = afterTranslation
        afterTranslation = nil
        switch outcome {
        case .translated(let text, let onDevice):
            guard writeToMessage(text) else { return }
            translated = source
            let direction = Translator.isArabic(source) ? "عربي ← إنجليزي" : "إنجليزي ← عربي"
            translationStatus = direction + (onDevice ? " · على الجهاز" : " · أونلاين")
            showDraft()
            next?()
        case .failed(let message):
            translationStatus = message
            showDraft()
        }
    }

    private func whenTranslated(_ action: @escaping () -> Void) {
        guard !draftToTranslate.isEmpty, draftToTranslate != translated else { return action() }
        translateDraft(immediately: true)
        afterTranslation = action
    }

    /// Replaces only what the keyboard wrote. Stops if the message was changed some other way.
    private func writeToMessage(_ text: String) -> Bool {
        let proxy = textDocumentProxy
        guard TextEdit.ends(proxy.documentContextBeforeInput ?? "", with: written) else {
            translator.cancel()
            written = ""
            translationStatus = "الرسالة اتعدلت بره المربع. اقفل الترجمة وافتحها تاني"
            showDraft()
            return false
        }
        let edit = TextEdit.diff(from: written, to: text)
        lastWrite = Date()
        for _ in 0..<edit.delete { proxy.deleteBackward() }
        if !edit.insert.isEmpty { proxy.insertText(edit.insert) }
        written = text
        return true
    }

    /// After the app sends the message its field is empty, so the box starts fresh for the next one.
    private func noticeSentMessage() {
        guard composing == .translation, !written.isEmpty, Date().timeIntervalSince(lastWrite) > 0.4,
              !textDocumentProxy.hasText else { return }
        clearDraft()
    }

    private func clearDraft() {
        translator.cancel()
        draft = ""
        written = ""
        translated = ""
        translationStatus = ""
        afterTranslation = nil
        showDraft()
    }

    // MARK: KeyViewDelegate

    func keyDown(_ keyView: KeyView) {
        if prefs.haptics { haptic.impactOccurred() }
        guard prefs.preview, page != .numeric, case .text = keyView.key.action else { return }
        let frame = grid.convert(keyView.frame, to: view)
        let width = max(frame.width + 12, 44)
        let x = min(max(frame.midX - width / 2, 2), max(view.bounds.width - width - 2, 2))
        popup.show([keyView.key.label], selected: 0, highlight: false, fontSize: 28,
                   frame: CGRect(x: x, y: max(frame.minY - 50, 0), width: width, height: 50))
        popupOwner = keyView
    }

    func keyCommit(_ view: KeyView, option: String?) {
        toolsPinned = false
        defer {
            trackPersonal(typed: true)
            updateSuggestions()
        }
        if let option {
            type(option)
            return
        }
        switch view.key.action {
        case .text(let s): type(s)
        case .delete:
            if !undoFix() { erase() }
        case .enter: pressReturn()
        case .space: insertSpace()
        case .shift: tapShift()
        case .symbols: page = .symbols1; render()
        case .letters: page = .letters; render()
        case .nextSymbols: page = page == .symbols1 ? .symbols2 : .symbols1; render()
        case .globe: switchLanguage()
        case .tool(let tool): run(tool)
        case .gap: break
        }
    }

    private func type(_ text: String) {
        if text.first?.isLetter == true || text == "'" {
            lastFix = nil
        } else {
            finishWord(before: text)
        }
        insert(text)
        afterCharacter()
    }

    private func pressReturn() {
        switch composing {
        case .none:
            finishWord(before: "\n")
            textDocumentProxy.insertText("\n")
        case .some(.translation):
            whenTranslated { [weak self] in
                self?.textDocumentProxy.insertText("\n")
                self?.clearDraft()
            }
        default: composeAction()
        }
    }

    private func afterCharacter() {
        if shift == .once { shift = .off; render() }
    }

    private func insertSpace() {
        let before = context
        let quick = Date().timeIntervalSince(lastSpaceTap) < 0.35
        if quick, before.hasSuffix(" "), let c = before.dropLast().last, c.isLetter || c.isNumber {
            lastFix = nil
            erase()
            insert(". ")
            lastSpaceTap = .distantPast
        } else {
            finishWord(before: " ")
            insert(" ")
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
        if keyView.key.action == .symbols || keyView.key.action == .letters {
            openSettings(.main)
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

    private var swipeDistance: CGFloat { CGFloat(prefs.swipe.distance) }

    func spaceSwipe(_ keyView: KeyView, dx: CGFloat) {
        let target = abs(dx) >= swipeDistance ? language.other : language
        let space = grid.convert(keyView.frame, to: view)
        let width: CGFloat = 176
        popup.show(["‹     \(target.spaceLabel)     ›"], selected: 0, highlight: false, fontSize: 16,
                   frame: CGRect(x: space.midX - width / 2, y: space.minY - 56, width: width, height: 52))
        popupOwner = keyView
    }

    func spaceSwipeEnded(_ keyView: KeyView, dx: CGFloat) {
        if abs(dx) >= swipeDistance { switchLanguage() }
    }

    func cursorMoved(by steps: Int) {
        guard composing == nil else { return }    // The box is edited at its end.
        lastFix = nil
        // Offsets are logical, so dragging right in Arabic text means moving backwards.
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        let after = textDocumentProxy.documentContextAfterInput ?? ""
        let nearby = String(before.suffix(12)) + String(after.prefix(12))
        textDocumentProxy.adjustTextPosition(byCharacterOffset: Translator.isArabic(nearby) ? -steps : steps)
    }
}
