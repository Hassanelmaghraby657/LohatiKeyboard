import UIKit

/// Offers what was just copied, in the same place as the word suggestions.
final class OfferBar: UIView {
    private let more = UIButton(type: .system)
    private let close = UIButton(type: .system)
    private let codeButton = UIButton(type: .system)
    private let textButton = UIButton(type: .system)
    private var offer: ClipOffer?
    var onPick: ((String) -> Void)?
    var onShowTools: (() -> Void)?
    var onClose: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        semanticContentAttribute = .forceLeftToRight
        more.setImage(UIImage(systemName: "chevron.left"), for: .normal)
        more.accessibilityLabel = "الأدوات"
        more.addAction(UIAction { [weak self] _ in self?.onShowTools?() }, for: .touchUpInside)
        close.setImage(UIImage(systemName: "xmark"), for: .normal)
        close.accessibilityLabel = "إخفاء"
        close.addAction(UIAction { [weak self] _ in self?.onClose?() }, for: .touchUpInside)
        codeButton.addAction(UIAction { [weak self] _ in
            guard let self, let code = self.offer?.code else { return }
            self.onPick?(code)
        }, for: .touchUpInside)
        textButton.addAction(UIAction { [weak self] _ in
            guard let self, let text = self.offer?.text else { return }
            self.onPick?(text)
        }, for: .touchUpInside)
        [more, codeButton, textButton, close].forEach(addSubview)
        restyle()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(_ new: ClipOffer?) {
        offer = new
        restyle()
        setNeedsLayout()
    }

    func restyle() {
        backgroundColor = Theme.background
        more.tintColor = Theme.hint
        close.tintColor = Theme.hint
        codeButton.isHidden = offer?.code == nil
        textButton.isHidden = offer?.text == nil
        if let code = offer?.code {
            codeButton.configuration = chip(code, symbol: "key.fill", size: 19)
            codeButton.accessibilityLabel = "لصق رمز التحقق"
            codeButton.accessibilityValue = code
        }
        if let text = offer?.text {
            let start = text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60)
            let line = start.components(separatedBy: .newlines).joined(separator: " ")
            textButton.configuration = chip(line, symbol: "doc.on.clipboard", size: 15)
            textButton.accessibilityLabel = "لصق النص المنسوخ"
            textButton.accessibilityValue = line
        }
    }

    private func chip(_ title: String, symbol: String, size: CGFloat) -> UIButton.Configuration {
        var c = UIButton.Configuration.filled()
        c.attributedTitle = AttributedString(title, attributes: AttributeContainer([
            .font: UIFont.systemFont(ofSize: size, weight: .semibold)
        ]))
        c.titleLineBreakMode = .byTruncatingTail
        c.image = UIImage(systemName: symbol)
        c.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 13)
        c.imagePadding = 6
        c.contentInsets = NSDirectionalEdgeInsets(top: 2, leading: 10, bottom: 2, trailing: 10)
        c.baseBackgroundColor = Theme.key
        c.baseForegroundColor = Theme.text
        c.cornerStyle = .capsule
        return c
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h = bounds.height
        more.frame = CGRect(x: 0, y: 0, width: 40, height: h)
        close.frame = CGRect(x: bounds.width - 40, y: 0, width: 40, height: h)
        let room = CGRect(x: 42, y: 4, width: max(bounds.width - 84, 0), height: max(h - 8, 0))
        if codeButton.isHidden || textButton.isHidden {
            codeButton.frame = room
            textButton.frame = room
        } else {
            let half = max((room.width - 6) / 2, 0)
            codeButton.frame = CGRect(x: room.minX, y: room.minY, width: half, height: room.height)
            textButton.frame = CGRect(x: room.minX + half + 6, y: room.minY, width: half, height: room.height)
        }
    }
}
