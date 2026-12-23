import Foundation

struct ClipItem: Codable, Equatable {
    var text: String
    var pinned = false
}

/// Text history, stored only inside the extension's private container.
final class ClipboardStore {
    static let limit = 50
    private(set) var items: [ClipItem] = []
    private let url: URL

    init(directory: URL? = nil) {
        let dir = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("clipboard.json")
        if let data = try? Data(contentsOf: url),
           let saved = try? JSONDecoder().decode([ClipItem].self, from: data) {
            items = saved
        }
    }

    func add(_ text: String) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, text.count <= 20_000 else { return }
        let pinned = items.first { $0.text == text }?.pinned ?? false
        items.removeAll { $0.text == text }
        items.insert(ClipItem(text: text, pinned: pinned), at: 0)
        while items.count > Self.limit, let last = items.lastIndex(where: { !$0.pinned }) {
            items.remove(at: last)
        }
        sortAndSave()
    }

    func togglePin(at i: Int) {
        guard items.indices.contains(i) else { return }
        items[i].pinned.toggle()
        sortAndSave()
    }

    func remove(at i: Int) {
        guard items.indices.contains(i) else { return }
        items.remove(at: i)
        sortAndSave()
    }

    func clearUnpinned() {
        items.removeAll { !$0.pinned }
        sortAndSave()
    }

    private func sortAndSave() {
        items = items.filter(\.pinned) + items.filter { !$0.pinned }
        guard let data = try? JSONEncoder().encode(items) else { return }
        #if os(iOS)
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try? data.write(to: url, options: .atomic)
        #endif
    }
}
