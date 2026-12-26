import UIKit

enum SettingsPage { case main, theme, size, layout, buttons, touch, shortcuts, personal }

/// Settings as rounded cards, grouped the way Samsung Keyboard groups them.
final class SettingsPanel: UIView {
    private let scroll = UIScrollView()
    private let stack = UIStackView()
    private var prefs: Prefs
    let page: SettingsPage
    /// The flag asks for the panel to be drawn again, for changes that alter how it looks.
    var onChange: ((Prefs, Bool) -> Void)?
    var onOpen: ((SettingsPage) -> Void)?
    var onAddShortcut: (() -> Void)?
    /// Add an entry (nil) or edit the given one.
    var onEditPersonal: ((String?) -> Void)?
    var onRemovePersonal: ((String) -> Void)?
    private let personal: [PersonalItem]

    var scrollOffset: CGPoint {
        get { scroll.contentOffset }
        set { layoutIfNeeded(); scroll.contentOffset = newValue }
    }

    init(prefs: Prefs, page: SettingsPage, personal: [PersonalItem]) {
        self.prefs = prefs
        self.personal = personal
        self.page = page
        super.init(frame: .zero)
        backgroundColor = Theme.background
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scroll)
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -12),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -10)
        ])
        switch page {
        case .main: buildMain()
        case .theme: buildTheme()
        case .size: buildSize()
        case .layout: buildLayout()
        case .buttons: buildButtons()
        case .touch: buildTouch()
        case .shortcuts: buildShortcuts()
        case .personal: buildPersonal()
        }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func change(redraw: Bool, _ edit: (inout Prefs) -> Void) {
        edit(&prefs)
        onChange?(prefs, redraw)
    }

    // MARK: Pages

    private func buildMain() {
        heading("الكتابة الذكية")
        card([
            toggle("الكلمات المقترحة", nil, \.predictive),
            toggle("التصحيح التلقائي", "امسح بعد التصحيح على طول عشان ترجع كلمتك", \.autoReplace),
            toggle("اقتراح الإيموجي", nil, \.emojiHints),
            toggle("اقتراح المنسوخ وأكواد التحقق", "آخر نص منسوخ يظهر فوق الحروف لمدة ٥ دقايق", \.clipOffers),
            link("بياناتي", "إيميلات وأرقام تظهر من أول حرفين", .personal),
            link("اختصارات النص", "\(prefs.shortcuts.count) اختصار", .shortcuts),
            toggle("تعلّم كلماتي", "كلمات وإيميلات وأرقام. الإيقاف بيمسح اللي اتعلمه", \.learning)
        ])
        heading("الترجمة")
        card([
            toggle("الترجمة أونلاين", "لو لغات Apple مش متنزلة، النص بيتبعت لخدمة MyMemory وانت بتكتب", \.onlineTranslate)
        ])
        heading("الشكل والتخطيط")
        card([
            toggle("البار العلوي", "لو قفلته، اضغط مطولًا على زرار الرموز لفتح الإعدادات", \.toolbarOn),
            toggle("تباين عالي", nil, \.highContrast, redraw: true),
            link("الثيم", prefs.highContrast ? "متوقف مع التباين العالي" : "\(prefs.theme.title)، \(prefs.shape.title)", .theme),
            link("الحجم والخط", "الارتفاع \(percent(prefs.height))، الخط \(percent(prefs.font))", .size),
            link("التخطيط", prefs.numberRow ? "صف الأرقام ظاهر" : "صف الأرقام مخفي", .layout),
            link("أماكن الزراير", "جنب المسطرة وفي البار", .buttons)
        ])
        heading("السحب واللمس")
        card([link("السحب واللمس والاهتزاز", "المسطرة \(prefs.swipe.title)، الضغط المطوّل \(prefs.hold.title)", .touch)])
        stack.setCustomSpacing(16, after: stack.arrangedSubviews[stack.arrangedSubviews.count - 1])
        stack.addArrangedSubview(chip("رجوع للشكل الأصلي", selected: false) { [weak self] in
            self?.change(redraw: true) { $0.resetLook() }
        })
    }

    private func buildTheme() {
        backRow("الثيم")
        let themes = ThemeName.allCases
        for start in stride(from: 0, to: themes.count, by: 3) {
            stack.addArrangedSubview(row(themes[start..<min(start + 3, themes.count)].map(swatch)))
        }
        heading("شكل الزراير")
        stack.addArrangedSubview(row(KeyShape.allCases.map { shape in
            chip(shape.title, selected: shape == prefs.shape) { [weak self] in
                self?.change(redraw: true) { $0.shape = shape }
            }
        }))
    }

    private func buildSize() {
        backRow("الحجم والخط")
        card([
            slider("ارتفاع الكيبورد", \.height, Prefs.heightRange),
            slider("حجم الحروف", \.font, Prefs.fontRange)
        ])
    }

    private func buildLayout() {
        backRow("التخطيط")
        card([
            toggle("صف الأرقام", "لو قفلته، الأرقام بالضغط المطوّل على أول صف", \.numberRow),
            toggle("الرموز الصغيرة على الحروف", "الضغط المطوّل بيفضل شغال", \.hints),
            toggle("أرقام عربية ١٢٣", "مع الكيبورد العربي", \.arabicDigits)
        ])
    }

    private func buildButtons() {
        backRow("أماكن الزراير")
        heading("جنب المسطرة: اختار مكان، وبعدها الزرار")
        let bottom = SlotEditor(slots: prefs.bottom, options: Slots.bottomOptions, spaceAfter: 1)
        bottom.onChange = { [weak self] slots in self?.change(redraw: true) { $0.bottom = slots } }
        stack.addArrangedSubview(bottom)
        heading("البار اللي فوق")
        let bar = SlotEditor(slots: prefs.toolbar, options: Slots.toolbarOptions, spaceAfter: nil)
        bar.onChange = { [weak self] slots in self?.change(redraw: true) { $0.toolbar = slots } }
        stack.addArrangedSubview(bar)
    }

    private func buildTouch() {
        backRow("السحب واللمس والاهتزاز")
        card([
            toggle("الاهتزاز عند الكتابة", nil, \.haptics),
            toggle("تكبير الحرف عند الضغط", nil, \.preview)
        ])
        heading("سحب المسطرة لتغيير اللغة")
        stack.addArrangedSubview(row(SwipeFeel.allCases.map { feel in
            chip(feel.title, selected: feel == prefs.swipe) { [weak self] in
                self?.change(redraw: true) { $0.swipe = feel }
            }
        }))
        heading("مدة الضغط المطوّل")
        stack.addArrangedSubview(row(HoldDelay.allCases.map { delay in
            chip(delay.title, selected: delay == prefs.hold) { [weak self] in
                self?.change(redraw: true) { $0.hold = delay }
            }
        }))
    }

    private func buildShortcuts() {
        backRow("اختصارات النص")
        stack.addArrangedSubview(chip("+ إضافة اختصار", selected: true) { [weak self] in self?.onAddShortcut?() })
        if !prefs.shortcuts.isEmpty {
            card(prefs.shortcuts.map { item in
                let trash = UIButton(type: .system)
                trash.setImage(UIImage(systemName: "trash"), for: .normal)
                trash.tintColor = Theme.accent
                trash.accessibilityLabel = "حذف \(item.key)"
                trash.widthAnchor.constraint(equalToConstant: 44).isActive = true
                trash.addAction(UIAction { [weak self] _ in
                    self?.change(redraw: true) { $0.shortcuts.removeAll { $0 == item } }
                }, for: .touchUpInside)
                return line(labels(item.key, item.text), trash)
            })
        }
        heading("اكتب الاختصار وبعده مسافة، وهيتحول للنص الكامل")
    }

    private func buildPersonal() {
        backRow("بياناتي")
        stack.addArrangedSubview(chip("+ إضافة إيميل أو رقم أو نص", selected: true) { [weak self] in self?.onEditPersonal?(nil) })
        if !personal.isEmpty {
            card(personal.map { item in
                let edit = icon("pencil", "تعديل \(item.value)") { [weak self] in self?.onEditPersonal?(item.value) }
                let trash = icon("trash", "حذف \(item.value)") { [weak self] in self?.onRemovePersonal?(item.value) }
                let buttons = UIStackView(arrangedSubviews: [edit, trash])
                return line(labels(item.value, item.manual ? "إضافة يدوية" : "اتعلمه الكيبورد"), buttons)
            })
        }
        heading("بيظهروا من أول حرفين أو رقمين. أي إيميل أو رقم تليفون تكتبه مرتين بيتضاف لوحده. ما تحفظش هنا باسورد أو رقم بطاقة")
    }

    private func icon(_ symbol: String, _ label: String, action: @escaping () -> Void) -> UIButton {
        let b = UIButton(type: .system)
        b.setImage(UIImage(systemName: symbol), for: .normal)
        b.tintColor = Theme.accent
        b.accessibilityLabel = label
        b.widthAnchor.constraint(equalToConstant: 44).isActive = true
        b.heightAnchor.constraint(equalToConstant: 44).isActive = true
        b.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return b
    }

    // MARK: Pieces

    private func percent(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }

    private func heading(_ text: String) {
        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.textColor = Theme.hint
        label.textAlignment = .right
        label.numberOfLines = 0
        if let last = stack.arrangedSubviews.last { stack.setCustomSpacing(16, after: last) }
        stack.addArrangedSubview(label)
    }

    private func backRow(_ title: String) {
        let b = UIButton(type: .system)
        b.setTitle("‹  " + title, for: .normal)
        b.setTitleColor(Theme.text, for: .normal)
        b.titleLabel?.font = .systemFont(ofSize: 18, weight: .bold)
        b.contentHorizontalAlignment = .left
        b.semanticContentAttribute = .forceLeftToRight
        b.accessibilityLabel = "رجوع"
        b.heightAnchor.constraint(equalToConstant: 40).isActive = true
        b.addAction(UIAction { [weak self] _ in self?.onOpen?(.main) }, for: .touchUpInside)
        stack.addArrangedSubview(b)
    }

    private func card(_ rows: [UIView]) {
        let inner = UIStackView()
        inner.axis = .vertical
        inner.translatesAutoresizingMaskIntoConstraints = false
        for (i, r) in rows.enumerated() {
            if i > 0 {
                let rule = UIView()
                rule.backgroundColor = Theme.hint.withAlphaComponent(0.25)
                rule.heightAnchor.constraint(equalToConstant: 0.7).isActive = true
                inner.addArrangedSubview(rule)
            }
            inner.addArrangedSubview(r)
        }
        let c = UIView()
        c.backgroundColor = Theme.special
        c.layer.cornerRadius = 18
        c.addSubview(inner)
        NSLayoutConstraint.activate([
            inner.topAnchor.constraint(equalTo: c.topAnchor, constant: 4),
            inner.bottomAnchor.constraint(equalTo: c.bottomAnchor, constant: -4),
            inner.leadingAnchor.constraint(equalTo: c.leadingAnchor, constant: 14),
            inner.trailingAnchor.constraint(equalTo: c.trailingAnchor, constant: -14)
        ])
        stack.addArrangedSubview(c)
    }

    private func labels(_ title: String, _ detail: String?) -> UIStackView {
        let top = UILabel()
        top.text = title
        top.font = .systemFont(ofSize: 16)
        top.textColor = Theme.text
        top.textAlignment = .right
        top.numberOfLines = 0
        let column = UIStackView(arrangedSubviews: [top])
        column.axis = .vertical
        column.spacing = 2
        if let detail {
            let sub = UILabel()
            sub.text = detail
            sub.font = .systemFont(ofSize: 12)
            sub.textColor = Theme.accent
            sub.textAlignment = .right
            sub.numberOfLines = 0
            column.addArrangedSubview(sub)
        }
        return column
    }

    private func line(_ text: UIView, _ control: UIView) -> UIStackView {
        control.setContentHuggingPriority(.required, for: .horizontal)
        control.setContentCompressionResistancePriority(.required, for: .horizontal)
        let r = UIStackView(arrangedSubviews: [text, control])
        r.semanticContentAttribute = .forceRightToLeft
        r.alignment = .center
        r.spacing = 12
        r.isLayoutMarginsRelativeArrangement = true
        r.layoutMargins = UIEdgeInsets(top: 9, left: 0, bottom: 9, right: 0)
        r.heightAnchor.constraint(greaterThanOrEqualToConstant: 50).isActive = true
        return r
    }

    private func toggle(_ title: String, _ detail: String?, _ path: WritableKeyPath<Prefs, Bool>, redraw: Bool = false) -> UIView {
        let s = UISwitch()
        s.isOn = prefs[keyPath: path]
        s.onTintColor = UIColor.systemBlue
        s.accessibilityLabel = title
        s.addAction(UIAction { [weak self] action in
            guard let sender = action.sender as? UISwitch else { return }
            let on = sender.isOn
            self?.change(redraw: redraw) { $0[keyPath: path] = on }
        }, for: .valueChanged)
        return line(labels(title, detail), s)
    }

    private func link(_ title: String, _ detail: String?, _ target: SettingsPage) -> UIView {
        let chevron = UIImageView(image: UIImage(systemName: "chevron.left"))
        chevron.tintColor = Theme.hint
        chevron.contentMode = .center
        let content = line(labels(title, detail), chevron)
        content.isUserInteractionEnabled = false
        content.translatesAutoresizingMaskIntoConstraints = false
        let control = UIControl()
        control.isAccessibilityElement = true
        control.accessibilityLabel = title
        control.accessibilityTraits = .button
        control.addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: control.topAnchor),
            content.bottomAnchor.constraint(equalTo: control.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: control.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: control.trailingAnchor)
        ])
        control.addAction(UIAction { [weak self] _ in self?.onOpen?(target) }, for: .touchUpInside)
        return control
    }

    private func slider(_ title: String, _ path: WritableKeyPath<Prefs, Double>, _ range: ClosedRange<Double>) -> UIView {
        let text = labels("\(title): \(percent(prefs[keyPath: path]))", nil)
        let s = UISlider()
        s.minimumValue = Float(range.lowerBound)
        s.maximumValue = Float(range.upperBound)
        s.value = Float(prefs[keyPath: path])
        s.minimumTrackTintColor = Theme.accent
        s.accessibilityLabel = title
        s.semanticContentAttribute = .forceLeftToRight
        s.addAction(UIAction { [weak self, weak text] action in
            guard let self, let sender = action.sender as? UISlider else { return }
            // Steps of 5% make it easy to return to an exact size.
            let value = (Double(sender.value) * 20).rounded() / 20
            (text?.arrangedSubviews.first as? UILabel)?.text = "\(title): \(self.percent(value))"
            if value != self.prefs[keyPath: path] { self.change(redraw: false) { $0[keyPath: path] = value } }
        }, for: .valueChanged)
        let column = UIStackView(arrangedSubviews: [text, s])
        column.axis = .vertical
        column.spacing = 6
        column.isLayoutMarginsRelativeArrangement = true
        column.layoutMargins = UIEdgeInsets(top: 10, left: 0, bottom: 10, right: 0)
        return column
    }

    private func row(_ views: [UIView]) -> UIStackView {
        let r = UIStackView(arrangedSubviews: views)
        r.semanticContentAttribute = .forceRightToLeft
        r.distribution = .fillEqually
        r.spacing = 8
        return r
    }

    private func swatch(_ theme: ThemeName) -> UIView {
        let p = theme.palette(dark: theme.isDark ?? (traitCollection.userInterfaceStyle == .dark))
        let b = chip(theme.title, selected: theme == prefs.theme) { [weak self] in
            self?.change(redraw: true) {
                $0.theme = theme
                $0.highContrast = false
            }
        }
        b.backgroundColor = Theme.color(p.key)
        b.setTitleColor(Theme.color(p.text), for: .normal)
        return b
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> UIButton {
        let b = UIButton(type: .custom)
        b.setTitle(title, for: .normal)
        b.setTitleColor(Theme.text, for: .normal)
        b.titleLabel?.font = .systemFont(ofSize: 14, weight: selected ? .semibold : .regular)
        b.titleLabel?.adjustsFontSizeToFitWidth = true
        b.backgroundColor = Theme.key
        b.layer.cornerRadius = 12
        b.layer.borderWidth = selected ? 2.5 : 0
        b.layer.borderColor = Theme.accent.resolvedColor(with: traitCollection).cgColor
        b.accessibilityTraits = selected ? [.button, .selected] : .button
        b.heightAnchor.constraint(equalToConstant: 44).isActive = true
        b.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return b
    }
}

/// Top line: the real order of the buttons. Bottom line: what can go in the selected place.
final class SlotEditor: UIView {
    private let slots: [Tool]
    private let options: [Tool]
    private let spaceAfter: Int?
    private var selected: Int?
    private var slotButtons: [UIButton] = []
    private let optionRow = UIStackView()
    var onChange: (([Tool]) -> Void)?

    init(slots: [Tool], options: [Tool], spaceAfter: Int?) {
        self.slots = slots
        self.options = options
        self.spaceAfter = spaceAfter
        super.init(frame: .zero)
        let slotRow = UIStackView()
        for r in [slotRow, optionRow] {
            r.semanticContentAttribute = .forceLeftToRight
            r.spacing = 6
            r.distribution = .fillEqually
            // Below required, so the stack can collapse a hidden row to zero.
            let height = r.heightAnchor.constraint(equalToConstant: 42)
            height.priority = UILayoutPriority(999)
            height.isActive = true
        }
        for (i, tool) in slots.enumerated() {
            let b = button(tool) { [weak self] in self?.select(i) }
            slotButtons.append(b)
            slotRow.addArrangedSubview(b)
            if i == spaceAfter {
                let space = UILabel()
                space.text = "المسطرة"
                space.textAlignment = .center
                space.font = .systemFont(ofSize: 12)
                space.textColor = Theme.hint
                space.backgroundColor = Theme.special
                space.layer.cornerRadius = 9
                space.clipsToBounds = true
                slotRow.addArrangedSubview(space)
            }
        }
        for tool in options {
            optionRow.addArrangedSubview(button(tool) { [weak self] in self?.pick(tool) })
        }
        optionRow.isHidden = true
        let column = UIStackView(arrangedSubviews: [slotRow, optionRow])
        column.axis = .vertical
        column.spacing = 8
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: topAnchor),
            column.bottomAnchor.constraint(equalTo: bottomAnchor),
            column.leadingAnchor.constraint(equalTo: leadingAnchor),
            column.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func select(_ i: Int) {
        selected = selected == i ? nil : i
        for (n, b) in slotButtons.enumerated() {
            b.layer.borderWidth = n == selected ? 2.5 : 0
        }
        optionRow.isHidden = selected == nil
    }

    private func pick(_ tool: Tool) {
        guard let selected else { return }
        let next = Slots.assign(tool, to: selected, in: slots)
        if next != slots { onChange?(next) }
    }

    private func button(_ tool: Tool, action: @escaping () -> Void) -> UIButton {
        let b = UIButton(type: .custom)
        if let symbol = tool.symbol {
            b.setImage(UIImage(systemName: symbol), for: .normal)
        } else {
            b.setTitle(tool == .comma ? "،" : ".", for: .normal)
            b.setTitleColor(Theme.text, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 22)
        }
        b.tintColor = Theme.text
        b.backgroundColor = Theme.key
        b.layer.cornerRadius = 9
        b.layer.borderColor = Theme.accent.resolvedColor(with: traitCollection).cgColor
        b.accessibilityLabel = tool.title
        b.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return b
    }
}

/// Hosts a panel above a bar that always offers a way back to the letters.
final class PanelContainer: UIView {
    let content: UIView
    private let back = UIButton(type: .system)
    private let trailing = UIButton(type: .system)
    private var timer: Timer?

    init(content: UIView, backTitle: String, onBack: @escaping () -> Void,
         trailingTitle: String?, trailingSymbol: String?, repeats: Bool, onTrailing: (() -> Void)?) {
        self.content = content
        super.init(frame: .zero)
        backgroundColor = Theme.background
        back.setTitle(backTitle, for: .normal)
        back.setTitleColor(Theme.text, for: .normal)
        back.backgroundColor = Theme.special
        back.layer.cornerRadius = 8
        back.addAction(UIAction { _ in onBack() }, for: .touchUpInside)
        trailing.setTitle(trailingTitle, for: .normal)
        if let trailingSymbol { trailing.setImage(UIImage(systemName: trailingSymbol), for: .normal) }
        trailing.tintColor = Theme.text
        trailing.setTitleColor(Theme.text, for: .normal)
        trailing.isHidden = onTrailing == nil
        if repeats {
            // Fires on touch, then keeps going while the finger stays down.
            trailing.addAction(UIAction { [weak self] _ in
                onTrailing?()
                self?.timer?.invalidate()
                let started = Date()
                self?.timer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { _ in
                    if Date().timeIntervalSince(started) > 0.4 { onTrailing?() }
                }
            }, for: .touchDown)
            for event in [UIControl.Event.touchUpInside, .touchUpOutside, .touchCancel] {
                trailing.addAction(UIAction { [weak self] _ in self?.timer?.invalidate() }, for: event)
            }
        } else {
            trailing.addAction(UIAction { _ in onTrailing?() }, for: .touchUpInside)
        }
        [content, back, trailing].forEach(addSubview)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    deinit { timer?.invalidate() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let bar: CGFloat = 42
        content.frame = CGRect(x: 0, y: 0, width: bounds.width, height: max(bounds.height - bar, 0))
        back.frame = CGRect(x: 4, y: bounds.height - bar + 4, width: 70, height: bar - 8)
        trailing.frame = CGRect(x: bounds.width - 154, y: bounds.height - bar + 4, width: 150, height: bar - 8)
        trailing.contentHorizontalAlignment = .right
    }
}
