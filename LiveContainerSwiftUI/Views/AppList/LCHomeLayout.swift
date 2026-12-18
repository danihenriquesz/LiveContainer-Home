// LiveContainer Home • 2026-12-17
// Pure layout and Dock rules. Also compiled by the standalone tests.
import Foundation

struct LCHomeLayout {
    let columns: Int
    let rows: Int
    let icon: CGFloat
    let rowHeight: CGFloat
    var capacity: Int { columns * rows }

    init(width: CGFloat, height: CGFloat, large: Bool, names: Bool) {
        let maxColumns = width < 500 ? (large ? 3 : 4) : (large ? 6 : 8)
        let minCell: CGFloat = large ? 94 : 72
        let n = min(maxColumns, max(1, Int(max(width, 0) / minCell)))
        let size = max(44, min(large ? 78 : 62, floor(width / CGFloat(n)) - 12))
        let minimum = size + (names ? 32 : 14)
        let count = max(1, min(9, Int(max(height, 0) / minimum)))
        columns = n
        icon = size
        rows = count
        rowHeight = max(minimum, min(minimum + 24, floor(height / CGFloat(count))))
    }

    func pages(for count: Int) -> Int {
        max(1, (max(0, count) + capacity - 1) / capacity)
    }

    func slice<T>(_ apps: [T], page: Int) -> ArraySlice<T> {
        guard page >= 0, page < pages(for: apps.count) else { return apps.prefix(0) }
        return apps.dropFirst(page * capacity).prefix(capacity)
    }
}

enum LCHomeDock {
    static let limit = 4

    static func decode(_ encoded: String, visible: Set<String>) -> [String] {
        let stored = (try? JSONDecoder().decode([String].self, from: Data(encoded.utf8))) ?? []
        var result: [String] = []
        for id in stored where visible.contains(id) && !result.contains(id) {
            result.append(id)
            if result.count == limit { break }
        }
        return result
    }

    static func encode(_ ids: [String]) -> String {
        guard let data = try? JSONEncoder().encode(Array(ids.prefix(limit))) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }

    static func toggling(_ id: String, in current: [String]) -> [String] {
        if current.contains(id) { return current.filter { $0 != id } }
        return current.count < limit ? current + [id] : current
    }
}

struct LCHomeItem<Model>: Identifiable {
    let model: Model
    let id: String
}

struct LCHomeContent<Model> {
    typealias Item = LCHomeItem<Model>
    let visible: [Item]
    let pins: [String]
    let dock: [Item]
    let grid: [Item]

    init(_ models: [Model], saved: String, query: String, searching: Bool, showDock: Bool = true,
         visibleID: (Model) -> String?, matches: (Model, String) -> Bool) {
        let apps: [Item] = models.compactMap { app in
            guard let id = visibleID(app) else { return nil }
            return Item(model: app, id: id)
        }
        let pinned = LCHomeDock.decode(saved, visible: Set(apps.map(\.id)))
        visible = apps
        pins = pinned
        dock = showDock ? pinned.compactMap { id in apps.first { $0.id == id } } : []
        if searching {
            let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
            grid = apps.filter { term.isEmpty || matches($0.model, term) }
        } else if !showDock {
            grid = apps
        } else {
            grid = apps.filter { !pinned.contains($0.id) }
        }
    }
}
