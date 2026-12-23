import UIKit

final class ClipboardPanel: UIView, UITableViewDataSource, UITableViewDelegate {
    private let store: ClipboardStore
    private let table = UITableView(frame: .zero, style: .plain)
    private let empty = UILabel()
    private let clear = UIButton(type: .system)
    var onPick: ((String) -> Void)?

    init(store: ClipboardStore, hasAccess: Bool) {
        self.store = store
        super.init(frame: .zero)
        backgroundColor = Theme.background
        table.backgroundColor = .clear
        table.dataSource = self
        table.delegate = self
        table.register(UITableViewCell.self, forCellReuseIdentifier: "clip")
        empty.text = hasAccess ? "انسخ أي نص وهيظهر هنا" : "فعّل «السماح بالوصول الكامل» من إعدادات لوحة المفاتيح"
        empty.textColor = Theme.hint
        empty.numberOfLines = 0
        empty.textAlignment = .center
        clear.setTitle("مسح غير المثبت", for: .normal)
        clear.addAction(UIAction { [weak self] _ in
            self?.store.clearUnpinned()
            self?.reload()
        }, for: .touchUpInside)
        [table, empty, clear].forEach(addSubview)
        reload()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func reload() {
        table.reloadData()
        empty.isHidden = !store.items.isEmpty
        clear.isHidden = store.items.isEmpty
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        table.frame = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height - 36)
        clear.frame = CGRect(x: 0, y: bounds.height - 36, width: bounds.width, height: 36)
        empty.frame = bounds.insetBy(dx: 30, dy: 30)
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { store.items.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "clip", for: indexPath)
        let item = store.items[indexPath.row]
        var content = cell.defaultContentConfiguration()
        content.text = String(item.text.prefix(200))
        content.textProperties.numberOfLines = 2
        content.textProperties.font = .systemFont(ofSize: 15)
        content.textProperties.color = Theme.text
        content.image = item.pinned ? UIImage(systemName: "pin.fill") : nil
        cell.contentConfiguration = content
        cell.backgroundColor = .clear
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        onPick?(store.items[indexPath.row].text)
    }

    func tableView(_ tableView: UITableView,
                   trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let delete = UIContextualAction(style: .destructive, title: "حذف") { [weak self] _, _, done in
            self?.store.remove(at: indexPath.row)
            self?.reload()
            done(true)
        }
        let title = store.items[indexPath.row].pinned ? "إلغاء" : "تثبيت"
        let pin = UIContextualAction(style: .normal, title: title) { [weak self] _, _, done in
            self?.store.togglePin(at: indexPath.row)
            self?.reload()
            done(true)
        }
        return UISwipeActionsConfiguration(actions: [delete, pin])
    }
}

final class EmojiPanel: UIView, UICollectionViewDataSource, UICollectionViewDelegate {
    private static let emoji = Array("😀😃😄😁😆😅😂🤣😊😇🙂🙃😉😌😍🥰😘😗😋😛😜🤪🤨🧐🤓😎🤩🥳😏😒😞😔😟😕🙁😣😖😫😩🥺😢😭😤😠😡🤬🤯😳🥵🥶😱😨😰😥😓🤗🤔🤭🤫🤥😶😐😑😬🙄😯😴🤤😪🤐🥴🤢🤮🤧😷🤒🤕👋🤚✋👌🤌✌🤞🤟🤘👈👉👆👇👍👎✊👊🤛🤜👏🙌👐🤲🤝🙏💪👀🧠👶👦👧👨👩👴👵❤🧡💛💚💙💜🖤🤍💔💕💞💓💗💖💘💯💢💥💫💦🔥⭐🌟✨⚡☀🌙🌈☁❄🌹🌷🌸🌻🌴🐶🐱🐭🐰🦊🐻🐼🦁🐸🐵🐔🦋🐝🍎🍌🍉🍇🍓🍕🍔🍟🍗🍰🎂🍫☕🍵⚽🏀🎮🎧🎵🎁🎉🎈🏆🚗✈🚀🏠🕌🕋📱💻⌚📷💡📌📎🔒🔑✅❌❓❗")
        .map(String.init)
    private let collection: UICollectionView
    var onPick: ((String) -> Void)?
    var onDelete: (() -> Void)?
    private let delete = UIButton(type: .system)

    override init(frame: CGRect) {
        let flow = UICollectionViewFlowLayout()
        flow.itemSize = CGSize(width: 42, height: 42)
        flow.minimumInteritemSpacing = 2
        flow.minimumLineSpacing = 2
        collection = UICollectionView(frame: .zero, collectionViewLayout: flow)
        super.init(frame: frame)
        backgroundColor = Theme.background
        collection.backgroundColor = .clear
        collection.dataSource = self
        collection.delegate = self
        collection.register(UICollectionViewListCell.self, forCellWithReuseIdentifier: "emoji")
        collection.contentInset = UIEdgeInsets(top: 4, left: 6, bottom: 4, right: 6)
        delete.setImage(UIImage(systemName: "delete.left"), for: .normal)
        delete.tintColor = Theme.text
        delete.addAction(UIAction { [weak self] _ in self?.onDelete?() }, for: .touchUpInside)
        addSubview(collection)
        addSubview(delete)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        collection.frame = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height - 40)
        delete.frame = CGRect(x: bounds.width - 60, y: bounds.height - 40, width: 60, height: 40)
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        Self.emoji.count
    }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "emoji", for: indexPath)
        let label = (cell.contentView.viewWithTag(7) as? UILabel) ?? {
            let l = UILabel(frame: cell.contentView.bounds)
            l.tag = 7
            l.font = .systemFont(ofSize: 29)
            l.textAlignment = .center
            l.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            cell.contentView.addSubview(l)
            return l
        }()
        label.text = Self.emoji[indexPath.item]
        return cell
    }
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        onPick?(Self.emoji[indexPath.item])
    }
}

final class SettingsPanel: UIView {
    init(rows: [(title: String, isOn: Bool, change: (Bool) -> Void)]) {
        super.init(frame: .zero)
        backgroundColor = Theme.background
        let stack = UIStackView(arrangedSubviews: rows.map { row in
            let label = UILabel()
            label.text = row.title
            label.textColor = Theme.text
            let toggle = UISwitch()
            toggle.isOn = row.isOn
            toggle.addAction(UIAction { action in
                if let s = action.sender as? UISwitch { row.change(s.isOn) }
            }, for: .valueChanged)
            let line = UIStackView(arrangedSubviews: [label, toggle])
            line.semanticContentAttribute = .forceRightToLeft
            line.distribution = .equalSpacing
            line.alignment = .center
            return line
        })
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 18),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 22),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -22)
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}

/// Appears in place of the toolbar while a translation is loading or ready.
final class TranslationStrip: UIView {
    private let label = UILabel()
    private let apply = UIButton(type: .system)
    private let close = UIButton(type: .system)
    var onApply: (() -> Void)?
    var onClose: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Theme.background
        label.font = .systemFont(ofSize: 14)
        label.numberOfLines = 2
        label.textColor = Theme.text
        label.textAlignment = .natural
        apply.setTitle("استبدال", for: .normal)
        close.setImage(UIImage(systemName: "xmark"), for: .normal)
        apply.addAction(UIAction { [weak self] _ in self?.onApply?() }, for: .touchUpInside)
        close.addAction(UIAction { [weak self] _ in self?.onClose?() }, for: .touchUpInside)
        [label, apply, close].forEach(addSubview)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(_ text: String, canApply: Bool) {
        label.text = text
        apply.isHidden = !canApply
        isHidden = false
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        close.frame = CGRect(x: 0, y: 0, width: 40, height: bounds.height)
        apply.frame = CGRect(x: bounds.width - 70, y: 0, width: 66, height: bounds.height)
        label.frame = CGRect(x: 44, y: 0, width: bounds.width - 118, height: bounds.height)
    }
}
