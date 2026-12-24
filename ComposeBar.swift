import UIKit

/// The box above the keys where text is typed before it reaches the message.
final class ComposeBar: UIView {
    static let height: CGFloat = 58
    private let box = UIView()
    private let status = UILabel()
    private let text = UILabel()
    private let close = UIButton(type: .system)
    private let action = UIButton(type: .system)
    var onClose: (() -> Void)?
    var onAction: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        semanticContentAttribute = .forceLeftToRight
        box.layer.cornerRadius = 12
        status.font = .systemFont(ofSize: 11, weight: .medium)
        status.textAlignment = .right
        status.adjustsFontSizeToFitWidth = true
        status.minimumScaleFactor = 0.7
        close.setImage(UIImage(systemName: "xmark"), for: .normal)
        close.accessibilityLabel = "إغلاق"
        close.addAction(UIAction { [weak self] _ in self?.onClose?() }, for: .touchUpInside)
        action.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
        action.titleLabel?.adjustsFontSizeToFitWidth = true
        action.addAction(UIAction { [weak self] _ in self?.onAction?() }, for: .touchUpInside)
        addSubview(box)
        [status, text, close, action].forEach(box.addSubview)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(draft: String, placeholder: String, status message: String, action title: String?) {
        backgroundColor = Theme.background
        box.backgroundColor = Theme.key
        box.layer.borderWidth = 1.5
        box.layer.borderColor = Theme.accent.resolvedColor(with: traitCollection).cgColor
        close.tintColor = Theme.text
        action.setTitleColor(Theme.accent, for: .normal)
        action.setTitle(title, for: .normal)
        action.isHidden = title == nil
        status.textColor = Theme.hint
        status.text = message

        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingHead
        let rightToLeft = draft.isEmpty || Translator.isArabic(draft)
        style.baseWritingDirection = rightToLeft ? .rightToLeft : .leftToRight
        style.alignment = rightToLeft ? .right : .left
        let shown = NSMutableAttributedString(
            string: draft.isEmpty ? placeholder : draft.replacingOccurrences(of: "\n", with: " "),
            attributes: [.font: UIFont.systemFont(ofSize: draft.isEmpty ? 14 : 18),
                         .foregroundColor: draft.isEmpty ? Theme.hint : Theme.text])
        if !draft.isEmpty {
            shown.append(NSAttributedString(string: "|", attributes: [
                .font: UIFont.systemFont(ofSize: 18), .foregroundColor: Theme.accent]))
        }
        shown.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: shown.length))
        text.attributedText = shown
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        box.frame = bounds.insetBy(dx: 6, dy: 4)
        let w = box.bounds.width, h = box.bounds.height
        let side: CGFloat = action.isHidden ? 10 : 74
        close.frame = CGRect(x: 0, y: 0, width: 38, height: h)
        action.frame = CGRect(x: w - 72, y: 0, width: 68, height: h)
        status.frame = CGRect(x: 40, y: 3, width: max(w - 40 - side, 0), height: 15)
        text.frame = CGRect(x: 40, y: 18, width: max(w - 40 - side, 0), height: h - 21)
    }
}
