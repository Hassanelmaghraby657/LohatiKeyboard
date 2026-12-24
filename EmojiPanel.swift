import UIKit

final class EmojiCell: UICollectionViewCell {
    private let label = UILabel()
    private let picture = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        label.font = .systemFont(ofSize: 30)
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        picture.contentMode = .scaleAspectFit
        contentView.addSubview(label)
        contentView.addSubview(picture)
        isAccessibilityElement = true
        accessibilityTraits = .button
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(_ emoji: String) {
        label.text = emoji
        picture.image = nil
        accessibilityLabel = emoji
    }

    func show(image: UIImage?) {
        label.text = nil
        picture.image = image
        accessibilityLabel = "استيكر"
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = contentView.bounds
        picture.frame = contentView.bounds.insetBy(dx: 4, dy: 4)
    }
}

final class EmojiHeader: UICollectionReusableView {
    let label = UILabel()
    override init(frame: CGRect) {
        super.init(frame: frame)
        label.font = .systemFont(ofSize: 12, weight: .semibold)
        label.textAlignment = .right
        addSubview(label)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = bounds.insetBy(dx: 8, dy: 0)
    }
}

/// All emoji by category, recents first, with the user's stickers in the last tab.
final class EmojiPanel: UIView, UICollectionViewDataSource, UICollectionViewDelegate {
    private struct Section { let title: String; let symbol: String; let items: [EmojiItem] }
    private static let symbols = ["face.smiling", "hand.raised", "pawprint", "fork.knife", "car",
                                  "soccerball", "lightbulb", "number", "flag"]
    private let sections: [Section]
    private let memory: EmojiMemory
    private let stickers: StickerStore
    private let hasAccess: Bool
    private let tabs = UIStackView()
    private var tabButtons: [UIButton] = []
    private let grid: UICollectionView
    private let stickerGrid: UICollectionView
    private let add = UIButton(type: .custom)
    private let note = UILabel()
    private var tonePicker: UIView?
    private var showsStickers = false
    var onPick: ((String) -> Void)?
    var onSearch: (() -> Void)?

    init(catalog: EmojiCatalog, memory: EmojiMemory, stickers: StickerStore, hasAccess: Bool) {
        self.memory = memory
        self.stickers = stickers
        self.hasAccess = hasAccess
        let recent = memory.recent.map { EmojiItem(base: $0, tones: [], words: []) }
        sections = [Section(title: "المستخدمة مؤخرًا", symbol: "clock", items: recent)]
            + zip(catalog.groups, Self.symbols).map { Section(title: $0.title, symbol: $1, items: $0.items) }
        let flow = UICollectionViewFlowLayout()
        flow.itemSize = CGSize(width: 42, height: 42)
        flow.minimumInteritemSpacing = 2
        flow.minimumLineSpacing = 2
        flow.headerReferenceSize = CGSize(width: 100, height: 24)
        grid = UICollectionView(frame: .zero, collectionViewLayout: flow)
        let large = UICollectionViewFlowLayout()
        large.itemSize = CGSize(width: 82, height: 82)
        large.minimumInteritemSpacing = 6
        large.minimumLineSpacing = 6
        stickerGrid = UICollectionView(frame: .zero, collectionViewLayout: large)
        super.init(frame: .zero)
        backgroundColor = Theme.background
        semanticContentAttribute = .forceLeftToRight

        for c in [grid, stickerGrid] {
            c.backgroundColor = .clear
            c.dataSource = self
            c.delegate = self
            c.register(EmojiCell.self, forCellWithReuseIdentifier: "cell")
            c.contentInset = UIEdgeInsets(top: 2, left: 6, bottom: 6, right: 6)
            c.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(held(_:))))
        }
        grid.register(EmojiHeader.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
                      withReuseIdentifier: "header")

        tabs.distribution = .fillEqually
        tabs.semanticContentAttribute = .forceLeftToRight
        tabs.addArrangedSubview(tab("magnifyingglass", "بحث") { [weak self] in self?.onSearch?() })
        for (i, section) in sections.enumerated() {
            let b = tab(section.symbol, section.title) { [weak self] in self?.jump(to: i) }
            tabButtons.append(b)
            tabs.addArrangedSubview(b)
        }
        let last = tab("photo.on.rectangle", "استيكرات") { [weak self] in self?.setStickers(true) }
        tabButtons.append(last)
        tabs.addArrangedSubview(last)

        add.setTitle("+ حوّل الصورة المنسوخة لاستيكر", for: .normal)
        add.setTitleColor(Theme.text, for: .normal)
        add.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        add.backgroundColor = Theme.key
        add.layer.cornerRadius = 12
        add.addAction(UIAction { [weak self] _ in self?.addSticker() }, for: .touchUpInside)
        note.font = .systemFont(ofSize: 12)
        note.textColor = Theme.hint
        note.textAlignment = .center
        note.numberOfLines = 2
        [tabs, grid, stickerGrid, add, note].forEach(addSubview)
        setStickers(false)
        highlight(recent.isEmpty ? 1 : 0)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width, top: CGFloat = 38
        tabs.frame = CGRect(x: 4, y: 0, width: w - 8, height: top)
        grid.frame = CGRect(x: 0, y: top, width: w, height: max(bounds.height - top, 0))
        add.frame = CGRect(x: 10, y: top + 2, width: w - 20, height: 38)
        note.frame = CGRect(x: 10, y: top + 42, width: w - 20, height: 32)
        stickerGrid.frame = CGRect(x: 0, y: top + 76, width: w, height: max(bounds.height - top - 76, 0))
        tonePicker?.frame = CGRect(x: 8, y: top + 8, width: w - 16, height: 58)
    }

    private func tab(_ symbol: String, _ name: String, action: @escaping () -> Void) -> UIButton {
        let b = UIButton(type: .system)
        b.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 14)), for: .normal)
        b.tintColor = Theme.text
        b.accessibilityLabel = name
        b.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return b
    }

    private func highlight(_ index: Int) {
        for (i, b) in tabButtons.enumerated() { b.tintColor = i == index ? Theme.accent : Theme.text }
    }

    private func jump(to section: Int) {
        setStickers(false)
        highlight(section)
        guard !sections[section].items.isEmpty else { return grid.setContentOffset(CGPoint(x: -6, y: -2), animated: false) }
        grid.scrollToItem(at: IndexPath(item: 0, section: section), at: .top, animated: false)
    }

    private func setStickers(_ on: Bool) {
        closeTones()
        showsStickers = on
        grid.isHidden = on
        [stickerGrid, add, note].forEach { $0.isHidden = !on }
        guard on else { return }
        highlight(tabButtons.count - 1)
        note.text = hasAccess
            ? "اضغط على الاستيكر، وبعدها الصقه في الرسالة. اضغط مطولًا للحذف"
            : "فعّل «السماح بالوصول الكامل» عشان الاستيكرات"
        stickerGrid.reloadData()
    }

    private func addSticker() {
        guard hasAccess else { return }
        note.text = stickers.addFromPasteboard() ?? "✅ اتضاف"
        stickerGrid.reloadData()
    }

    // MARK: Skin tones and deleting

    @objc private func held(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        if showsStickers {
            guard let path = stickerGrid.indexPathForItem(at: gesture.location(in: stickerGrid)) else { return }
            stickers.remove(stickers.files[path.item])
            stickerGrid.reloadData()
            note.text = "اتحذف"
        } else if let path = grid.indexPathForItem(at: gesture.location(in: grid)) {
            let item = sections[path.section].items[path.item]
            if !item.tones.isEmpty { chooseTone(item, at: path) }
        }
    }

    private func chooseTone(_ item: EmojiItem, at path: IndexPath) {
        closeTones()
        let buttons = ([item.base] + item.tones).enumerated().map { tone, emoji -> UIButton in
            let b = UIButton(type: .custom)
            b.setTitle(emoji, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 32)
            b.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                self.memory.setTone(tone, for: item)
                self.closeTones()
                self.grid.reloadItems(at: [path])
                self.onPick?(emoji)
            }, for: .touchUpInside)
            return b
        }
        let row = UIStackView(arrangedSubviews: buttons)
        row.distribution = .fillEqually
        row.backgroundColor = Theme.popup
        row.layer.cornerRadius = 14
        addSubview(row)
        tonePicker = row
        setNeedsLayout()
    }

    private func closeTones() {
        tonePicker?.removeFromSuperview()
        tonePicker = nil
    }

    // MARK: Collections

    func numberOfSections(in collectionView: UICollectionView) -> Int {
        collectionView === stickerGrid ? 1 : sections.count
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        collectionView === stickerGrid ? stickers.files.count : sections[section].items.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath)
        guard let cell = cell as? EmojiCell else { return cell }
        if collectionView === stickerGrid {
            cell.show(image: stickers.thumbnail(stickers.files[indexPath.item]))
        } else {
            cell.show(memory.shown(sections[indexPath.section].items[indexPath.item]))
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String,
                        at indexPath: IndexPath) -> UICollectionReusableView {
        let view = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "header", for: indexPath)
        if let header = view as? EmojiHeader {
            header.label.text = sections[indexPath.section].title
            header.label.textColor = Theme.hint
        }
        return view
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        if collectionView === stickerGrid {
            note.text = stickers.copy(stickers.files[indexPath.item])
                ? "✅ اتنسخ. اضغط مطولًا في خانة الرسالة واختار لصق" : "الاستيكر مش موجود"
            return
        }
        closeTones()
        onPick?(memory.shown(sections[indexPath.section].items[indexPath.item]))
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView === grid, !showsStickers,
              let first = grid.indexPathsForVisibleItems.map(\.section).min() else { return }
        highlight(first)
    }
}

/// One scrolling line of search results above the keys.
final class EmojiStrip: UIView, UICollectionViewDataSource, UICollectionViewDelegate {
    private let row: UICollectionView
    private let empty = UILabel()
    private(set) var emoji: [String] = []
    var onPick: ((String) -> Void)?

    override init(frame: CGRect) {
        let flow = UICollectionViewFlowLayout()
        flow.scrollDirection = .horizontal
        flow.itemSize = CGSize(width: 44, height: 44)
        flow.minimumLineSpacing = 2
        row = UICollectionView(frame: .zero, collectionViewLayout: flow)
        super.init(frame: frame)
        row.backgroundColor = .clear
        row.dataSource = self
        row.delegate = self
        row.register(EmojiCell.self, forCellWithReuseIdentifier: "cell")
        empty.font = .systemFont(ofSize: 14)
        empty.textAlignment = .center
        addSubview(row)
        addSubview(empty)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(_ emoji: [String], message: String) {
        backgroundColor = Theme.background
        self.emoji = emoji
        empty.text = message
        empty.textColor = Theme.hint
        empty.isHidden = !emoji.isEmpty
        row.reloadData()
        row.setContentOffset(.zero, animated: false)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        row.frame = bounds
        empty.frame = bounds
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { emoji.count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath)
        (cell as? EmojiCell)?.show(emoji[indexPath.item])
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        onPick?(emoji[indexPath.item])
    }
}
