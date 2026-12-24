import UIKit

final class ClipboardPanel: UIView, UITableViewDataSource, UITableViewDelegate {
    private let store: ClipboardStore
    private let table = UITableView(frame: .zero, style: .plain)
    private let empty = UILabel()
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
        [table, empty].forEach(addSubview)
        reload()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func reload() {
        table.reloadData()
        empty.isHidden = !store.items.isEmpty
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        table.frame = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height)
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
