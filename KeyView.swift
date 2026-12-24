import UIKit

/// Colours and shape in use. Views read these when they are built or restyled.
enum Theme {
    static var name = ThemeName.samsung
    static var shape = KeyShape.rounded
    static var highContrast = false
    static var fontScale: CGFloat = 1
    static var holdDelay: TimeInterval = 0.38

    static func color(_ v: UInt32) -> UIColor {
        UIColor(red: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255,
                blue: CGFloat(v & 255) / 255, alpha: 1)
    }
    private static func pick(_ part: KeyPath<Palette, UInt32>) -> UIColor {
        let theme = name
        if highContrast { return color(Palette.highContrast[keyPath: part]) }
        return UIColor { traits in
            color(theme.palette(dark: theme.isDark ?? (traits.userInterfaceStyle == .dark))[keyPath: part])
        }
    }
    static var background: UIColor { pick(\.background) }
    static var key: UIColor { pick(\.key) }
    static var special: UIColor { pick(\.special) }
    static var space: UIColor { pick(\.space) }
    static var pressed: UIColor { pick(\.pressed) }
    static var popup: UIColor { pick(\.popup) }
    static var text: UIColor { pick(\.text) }
    static var hint: UIColor { pick(\.hint) }
    static var accent: UIColor { pick(\.accent) }
}

protocol KeyViewDelegate: AnyObject {
    func keyDown(_ view: KeyView)
    func keyCommit(_ view: KeyView, option: String?)
    func keyLongPress(_ view: KeyView)
    func keyPopupMoved(_ view: KeyView, x: CGFloat)
    func keyEnded(_ view: KeyView)
    func spaceSwipe(_ view: KeyView, dx: CGFloat)
    func spaceSwipeEnded(_ view: KeyView, dx: CGFloat)
    func cursorMoved(by steps: Int)
    func popupSelection(for view: KeyView) -> String?
}

/// Fills its whole grid cell so there are no dead gaps; only the inset cap is drawn.
final class KeyView: UIView {
    weak var delegate: KeyViewDelegate?
    var shift: ShiftState = .off
    var key: Key { didSet { refresh() } }

    private let cap = UIView()
    private let label = UILabel()
    private let hintLabel = UILabel()
    private let icon = UIImageView()

    private enum Mode { case idle, pressing, swiping, cursor, popup, consumed }
    private var mode = Mode.idle
    private var startX: CGFloat = 0
    private var lastX: CGFloat = 0
    private var timer: Timer?

    init(key: Key) {
        self.key = key
        super.init(frame: .zero)
        semanticContentAttribute = .forceLeftToRight
        cap.isUserInteractionEnabled = false
        addSubview(cap)
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.6
        hintLabel.textAlignment = .right
        icon.contentMode = .center
        [label, hintLabel, icon].forEach(cap.addSubview)
        isAccessibilityElement = true
        accessibilityTraits = .keyboardKey
        refresh()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
    deinit { timer?.invalidate() }

    override func layoutSubviews() {
        super.layoutSubviews()
        cap.frame = bounds.insetBy(dx: 2.5, dy: 3.5)
        label.frame = cap.bounds.insetBy(dx: 2, dy: 0)
        icon.frame = cap.bounds
        hintLabel.frame = CGRect(x: 0, y: 1, width: cap.bounds.width - 4, height: 12)
    }

    func refresh() {
        cap.layer.cornerRadius = CGFloat(Theme.shape.radius)
        hintLabel.textColor = Theme.hint
        icon.tintColor = Theme.text
        label.text = key.label
        hintLabel.text = key.showsHint ? key.hint : nil
        cap.layer.borderWidth = Theme.highContrast ? 1.5 : 0
        cap.layer.borderColor = UIColor.white.cgColor
        hintLabel.font = .systemFont(ofSize: 9 * min(Theme.fontScale, 1.2))
        label.textColor = key.action == .enter ? Theme.accent : Theme.text
        var symbol: String?
        var name = key.label
        switch key.action {
        case .delete: symbol = "delete.left"; name = "Delete"
        case .shift:
            symbol = shift == .locked ? "capslock.fill" : (shift == .once ? "shift.fill" : "shift")
            name = "Shift"
        case .globe: symbol = "globe"; name = "Change language"
        case .space: name = "Space"
        case .tool(let tool): symbol = tool.symbol; name = tool.title
        case .enter where key.label.isEmpty: symbol = "return.left"; name = "Return"
        default: break
        }
        accessibilityLabel = name
        icon.image = symbol.flatMap {
            UIImage(systemName: $0, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17))
        }
        if case .text = key.action {
            label.font = .systemFont(ofSize: 21 * Theme.fontScale)
        } else {
            label.font = .systemFont(ofSize: (key.action == .space ? 12 : 15) * min(Theme.fontScale, 1.15))
        }
        paint()
    }

    private func paint() {
        if mode != .idle { cap.backgroundColor = Theme.pressed; return }
        switch key.action {
        case .text: cap.backgroundColor = Theme.shape == .flat ? .clear : Theme.key
        case .space: cap.backgroundColor = Theme.space
        default: cap.backgroundColor = Theme.shape == .flat ? .clear : Theme.special
        }
    }

    override func accessibilityActivate() -> Bool {
        delegate?.keyCommit(self, option: nil)
        return true
    }

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard mode == .idle, let touch = touches.first else { return }
        startX = touch.location(in: superview).x
        lastX = startX
        mode = .pressing
        paint()
        delegate?.keyDown(self)
        if key.action == .delete { delegate?.keyCommit(self, option: nil) }
        schedule(Theme.holdDelay, repeats: false) { [weak self] in self?.held() }
    }

    private func held() {
        guard mode == .pressing else { return }
        switch key.action {
        case .delete:
            mode = .consumed
            schedule(0.07, repeats: true) { [weak self] in
                guard let self else { return }
                self.delegate?.keyCommit(self, option: nil)
            }
        case .space:
            mode = .cursor
        case .globe, .symbols, .letters:
            mode = .consumed
            delegate?.keyLongPress(self)
        case .text where !key.popupOptions.isEmpty:
            mode = .popup
            delegate?.keyLongPress(self)
        default: break
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let x = touches.first?.location(in: superview).x else { return }
        switch mode {
        case .pressing where key.action == .space && abs(x - startX) > 14:
            mode = .swiping
            timer?.invalidate()
            delegate?.spaceSwipe(self, dx: x - startX)
        case .swiping:
            delegate?.spaceSwipe(self, dx: x - startX)
        case .cursor:
            let steps = Int((x - lastX) / 9)
            if steps != 0 {
                lastX += CGFloat(steps) * 9
                delegate?.cursorMoved(by: steps)
            }
        case .popup:
            delegate?.keyPopupMoved(self, x: x)
        default: break
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        let x = touches.first?.location(in: superview).x ?? startX
        let ended = mode
        finish()
        switch ended {
        case .pressing where key.action != .delete:
            delegate?.keyCommit(self, option: nil)
        case .popup:
            let option = delegate?.popupSelection(for: self)
            if let option { delegate?.keyCommit(self, option: option) }
        case .swiping:
            delegate?.spaceSwipeEnded(self, dx: x - startX)
        default: break
        }
        delegate?.keyEnded(self)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        finish()
        delegate?.keyEnded(self)
    }

    private func finish() {
        timer?.invalidate()
        timer = nil
        mode = .idle
        paint()
    }

    private func schedule(_ interval: TimeInterval, repeats: Bool, _ work: @escaping () -> Void) {
        timer?.invalidate()
        let t = Timer(timeInterval: interval, repeats: repeats) { _ in work() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
}

final class KeyGridView: UIView {
    private(set) var rows: [[Key]] = []
    private var views: [KeyView] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Reuses views when the key count is unchanged, so fast typing never loses an active touch.
    func update(_ newRows: [[Key]], shift: ShiftState, delegate: KeyViewDelegate) {
        rows = newRows
        let keys = newRows.flatMap { $0 }.filter { $0.action != .gap }
        if keys.count != views.count {
            views.forEach { $0.removeFromSuperview() }
            views = keys.map { KeyView(key: $0) }
            views.forEach { $0.delegate = delegate; addSubview($0) }
        }
        for (view, key) in zip(views, keys) {
            view.shift = shift
            view.key = key
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !rows.isEmpty else { return }
        let rowHeight = bounds.height / CGFloat(rows.count)
        var index = 0
        for (r, row) in rows.enumerated() {
            let unit = bounds.width / CGFloat(row.reduce(0) { $0 + $1.weight })
            var x: CGFloat = 0
            for key in row {
                let width = unit * CGFloat(key.weight)
                if key.action != .gap {
                    views[index].frame = CGRect(x: x, y: CGFloat(r) * rowHeight, width: width, height: rowHeight)
                    index += 1
                }
                x += width
            }
        }
    }
}

/// Long-press choices, and the "‹ EN(US) ›" bubble while swiping on space.
final class PopupView: UIView {
    private var labels: [UILabel] = []
    private(set) var options: [String] = []
    private(set) var selected = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 12
        layer.shadowOpacity = 0.35
        layer.shadowRadius = 8
        layer.shadowOffset = CGSize(width: 0, height: 3)
        isUserInteractionEnabled = false
        isHidden = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(_ options: [String], selected: Int, highlight: Bool, fontSize: CGFloat, frame: CGRect) {
        self.options = options
        self.frame = frame
        backgroundColor = Theme.popup
        labels.forEach { $0.removeFromSuperview() }
        let width = frame.width / CGFloat(max(options.count, 1))
        labels = options.enumerated().map { i, text in
            let l = UILabel(frame: CGRect(x: CGFloat(i) * width, y: 0, width: width, height: frame.height)
                .insetBy(dx: 2, dy: 4))
            // A dotted circle makes standalone diacritics visible.
            let isMark = text.unicodeScalars.allSatisfy { (0x064B...0x0652).contains($0.value) }
            l.text = isMark ? "\u{25CC}" + text : text
            l.font = .systemFont(ofSize: fontSize)
            l.adjustsFontSizeToFitWidth = true
            l.textAlignment = .center
            l.layer.cornerRadius = 8
            l.clipsToBounds = true
            addSubview(l)
            return l
        }
        select(selected, highlight: highlight)
        isHidden = false
    }

    func select(_ index: Int, highlight: Bool = true) {
        selected = index
        for (i, l) in labels.enumerated() {
            let on = highlight && i == index
            l.backgroundColor = on ? Theme.accent : .clear
            l.textColor = on ? Theme.background : Theme.text
        }
    }

    func select(atX x: CGFloat) {
        guard !options.isEmpty else { return }
        let i = Int((x / (bounds.width / CGFloat(options.count))).rounded(.down))
        select(min(max(i, 0), options.count - 1))
    }
}
