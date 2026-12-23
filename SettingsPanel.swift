import UIKit

struct SettingsState {
    var theme: ThemeName
    var shape: KeyShape
    var size: KeySize
    var bottom: [Tool]
    var toolbar: [Tool]
    var arabicDigits: Bool
    var haptics: Bool
    var learning: Bool
}

final class SettingsPanel: UIView {
    private let scroll = UIScrollView()
    private let stack = UIStackView()
    private let state: SettingsState
    private let onChange: (SettingsState) -> Void
    var scrollOffset: CGPoint {
        get { scroll.contentOffset }
        set { layoutIfNeeded(); scroll.contentOffset = newValue }
    }

    init(state: SettingsState, onChange: @escaping (SettingsState) -> Void) {
        self.state = state
        self.onChange = onChange
        super.init(frame: .zero)
        backgroundColor = Theme.background
        semanticContentAttribute = .forceLeftToRight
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
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -14)
        ])
        build()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func change(_ edit: (inout SettingsState) -> Void) {
        var next = state
        edit(&next)
        onChange(next)
    }

    private func build() {
        heading("اللون")
        let themes = ThemeName.allCases
        for start in stride(from: 0, to: themes.count, by: 4) {
            let part = Array(themes[start..<min(start + 4, themes.count)])
            stack.addArrangedSubview(row(part.map { theme in
                let dark = theme.isDark ?? (traitCollection.userInterfaceStyle == .dark)
                let p = theme.palette(dark: dark)
                let b = chip(theme.title, selected: theme == state.theme) { [weak self] in
                    self?.change { $0.theme = theme }
                }
                b.backgroundColor = Theme.color(p.key)
                b.setTitleColor(Theme.color(p.text), for: .normal)
                return b
            }))
        }
        heading("شكل الزراير")
        stack.addArrangedSubview(row(KeyShape.allCases.map { shape in
            chip(shape.title, selected: shape == state.shape) { [weak self] in self?.change { $0.shape = shape } }
        }))
        heading("حجم الكيبورد")
        stack.addArrangedSubview(row(KeySize.allCases.map { size in
            chip(size.title, selected: size == state.size) { [weak self] in self?.change { $0.size = size } }
        }))

        heading("الزراير جنب المسطرة: اختار مكان، وبعدها الزرار")
        let bottom = SlotEditor(slots: state.bottom, options: Slots.bottomOptions, spaceAfter: 1)
        bottom.onChange = { [weak self] slots in self?.change { $0.bottom = slots } }
        stack.addArrangedSubview(bottom)

        heading("زراير البار اللي فوق")
        let bar = SlotEditor(slots: state.toolbar, options: Slots.toolbarOptions, spaceAfter: nil)
        bar.onChange = { [weak self] slots in self?.change { $0.toolbar = slots } }
        stack.addArrangedSubview(bar)

        heading("الكتابة")
        toggle("أرقام عربية ١٢٣", state.arabicDigits) { [weak self] on in self?.change { $0.arabicDigits = on } }
        toggle("الاهتزاز عند الكتابة", state.haptics) { [weak self] on in self?.change { $0.haptics = on } }
        toggle("تعلّم كلماتي (الإيقاف بيمسحها)", state.learning) { [weak self] on in self?.change { $0.learning = on } }
    }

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

    private func row(_ views: [UIView]) -> UIStackView {
        let r = UIStackView(arrangedSubviews: views)
        r.semanticContentAttribute = .forceRightToLeft
        r.distribution = .fillEqually
        r.spacing = 8
        return r
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> UIButton {
        let b = UIButton(type: .custom)
        b.setTitle(title, for: .normal)
        b.setTitleColor(Theme.text, for: .normal)
        b.titleLabel?.font = .systemFont(ofSize: 14, weight: selected ? .semibold : .regular)
        b.titleLabel?.adjustsFontSizeToFitWidth = true
        b.backgroundColor = Theme.key
        b.layer.cornerRadius = 9
        b.layer.borderWidth = selected ? 2.5 : 0
        b.layer.borderColor = Theme.accent.resolvedColor(with: traitCollection).cgColor
        b.accessibilityTraits = selected ? [.button, .selected] : .button
        b.heightAnchor.constraint(equalToConstant: 42).isActive = true
        b.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return b
    }

    private func toggle(_ title: String, _ isOn: Bool, change: @escaping (Bool) -> Void) {
        let label = UILabel()
        label.text = title
        label.textColor = Theme.text
        label.font = .systemFont(ofSize: 16)
        let s = UISwitch()
        s.isOn = isOn
        s.addAction(UIAction { action in
            if let sender = action.sender as? UISwitch { change(sender.isOn) }
        }, for: .valueChanged)
        let line = UIStackView(arrangedSubviews: [label, s])
        line.semanticContentAttribute = .forceRightToLeft
        line.distribution = .equalSpacing
        line.alignment = .center
        line.heightAnchor.constraint(equalToConstant: 42).isActive = true
        stack.addArrangedSubview(line)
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

    init(content: UIView, backTitle: String, onBack: @escaping () -> Void,
         trailingTitle: String?, trailingSymbol: String?, onTrailing: (() -> Void)?) {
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
        trailing.addAction(UIAction { _ in onTrailing?() }, for: .touchUpInside)
        [content, back, trailing].forEach(addSubview)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let bar: CGFloat = 42
        content.frame = CGRect(x: 0, y: 0, width: bounds.width, height: max(bounds.height - bar, 0))
        back.frame = CGRect(x: 4, y: bounds.height - bar + 4, width: 70, height: bar - 8)
        trailing.frame = CGRect(x: bounds.width - 154, y: bounds.height - bar + 4, width: 150, height: bar - 8)
        trailing.contentHorizontalAlignment = .right
    }
}
