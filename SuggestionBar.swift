import UIKit

/// Three suggestions over the toolbar; the arrow brings the tools back.
final class SuggestionBar: UIView {
    private let more = UIButton(type: .system)
    private let buttons = (0..<3).map { _ in UIButton(type: .system) }
    private var words: [String] = []
    /// Emails and numbers need more room than words, so the best one gets half the bar.
    private var isWide = false
    var onPick: ((String) -> Void)?
    var onHold: ((String) -> Void)?
    var onShowTools: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        more.setImage(UIImage(systemName: "chevron.left"), for: .normal)
        more.accessibilityLabel = "الأدوات"
        more.addAction(UIAction { [weak self] _ in self?.onShowTools?() }, for: .touchUpInside)
        addSubview(more)
        for (i, b) in buttons.enumerated() {
            b.titleLabel?.font = .systemFont(ofSize: 17)
            b.titleLabel?.adjustsFontSizeToFitWidth = true
            b.titleLabel?.minimumScaleFactor = 0.6
            b.addAction(UIAction { [weak self] _ in
                guard let self, self.words.indices.contains(i) else { return }
                self.onPick?(self.words[i])
            }, for: .touchUpInside)
            b.titleLabel?.lineBreakMode = .byTruncatingMiddle
            b.tag = i
            b.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(held(_:))))
            addSubview(b)
        }
        restyle()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    @objc private func held(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, let i = gesture.view?.tag, words.indices.contains(i) else { return }
        onHold?(words[i])
    }

    func restyle() {
        backgroundColor = Theme.background
        more.tintColor = Theme.hint
        buttons.forEach { $0.setTitleColor(Theme.text, for: .normal) }
    }

    /// `stays` keeps an empty bar on screen when the user has turned the toolbar off.
    func show(_ newWords: [String], stays: Bool, wide: Bool = false) {
        isHidden = newWords.isEmpty && !stays
        if wide != isWide {
            isWide = wide
            setNeedsLayout()
        }
        guard newWords != words else { return }
        words = newWords
        UIView.performWithoutAnimation {
            for (i, b) in buttons.enumerated() {
                b.setTitle(i < words.count ? words[i] : nil, for: .normal)
                b.isEnabled = i < words.count
                b.layoutIfNeeded()
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        more.frame = CGRect(x: 0, y: 0, width: 40, height: bounds.height)
        let room = max(bounds.width - 44, 0)
        let middle = isWide ? room / 2 : room / 3
        let side = (room - middle) / 2
        // The best suggestion sits in the middle.
        let slots: [(CGFloat, CGFloat)] = [(side, middle), (0, side), (side + middle, side)]
        for (b, slot) in zip(buttons, slots) {
            b.frame = CGRect(x: 40 + slot.0, y: 0, width: slot.1, height: bounds.height).insetBy(dx: 3, dy: 0)
        }
    }
}
