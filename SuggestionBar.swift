import UIKit

/// Three suggestions over the toolbar; the arrow brings the tools back.
final class SuggestionBar: UIView {
    private let more = UIButton(type: .system)
    private let buttons = (0..<3).map { _ in UIButton(type: .system) }
    private var words: [String] = []
    var onPick: ((String) -> Void)?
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
            addSubview(b)
        }
        restyle()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func restyle() {
        backgroundColor = Theme.background
        more.tintColor = Theme.hint
        buttons.forEach { $0.setTitleColor(Theme.text, for: .normal) }
    }

    /// `stays` keeps an empty bar on screen when the user has turned the toolbar off.
    func show(_ newWords: [String], stays: Bool) {
        isHidden = newWords.isEmpty && !stays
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
        let width = (bounds.width - 44) / 3
        // The best suggestion sits in the middle.
        for (b, slot) in zip(buttons, [1, 0, 2]) {
            b.frame = CGRect(x: 40 + CGFloat(slot) * width, y: 0, width: width, height: bounds.height)
        }
    }
}
