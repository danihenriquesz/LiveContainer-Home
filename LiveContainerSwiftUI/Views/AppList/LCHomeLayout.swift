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

// A folder owns references to installations, never paths to their data containers.
// Its first member anchors the folder to the drop target in the user's sort order.
struct LCHomeFolder: Codable, Equatable, Identifiable {
    let id: String
    var name: String
    var members: [String]
}

struct LCHomePlacement: Equatable {
    private let visible: Set<String>
    private(set) var folders: [LCHomeFolder] = []
    private(set) var pins: [String] = []

    init(visible: Set<String>, savedFolders: String, savedPins: String) {
        self.visible = visible
        let saved = (try? JSONDecoder().decode([LCHomeFolder].self, from: Data(savedFolders.utf8))) ?? []
        var used = Set<String>()
        var seen = Set<String>()
        var replacements: [String: String] = [:]
        for var folder in saved {
            guard folder.id.hasPrefix("folder/"), !visible.contains(folder.id),
                  seen.insert(folder.id).inserted else { continue }
            var within = Set<String>()
            folder.members = folder.members.filter { visible.contains($0) && !used.contains($0) && within.insert($0).inserted }
            if folder.members.count < 2 {
                replacements[folder.id] = folder.members.first
                continue
            }
            used.formUnion(folder.members)
            folders.append(folder)
        }
        let roots = visible.subtracting(used).union(folders.map(\.id))
        let decoded = LCHomeDock.decode(savedPins, visible: roots.union(replacements.keys))
        for id in decoded {
            let item = replacements[id] ?? id
            if roots.contains(item), !pins.contains(item) { pins.append(item) }
        }
    }

    var encoded: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(folders) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }

    func containing(_ app: String) -> LCHomeFolder? {
        folders.first { $0.members.contains(app) }
    }

    mutating func group(_ source: String, onto target: String, defaultName: String) {
        guard source != target, visible.contains(source), containing(source) == nil else { return }
        if let index = folders.firstIndex(where: { $0.id == target }) {
            folders[index].members.append(source)
            pins.removeAll { $0 == source }
        } else if visible.contains(target), containing(target) == nil {
            let id = "folder/" + UUID().uuidString
            folders.append(LCHomeFolder(id: id, name: defaultName, members: [target, source]))
            pins.removeAll { $0 == source }
            pins = pins.map { $0 == target ? id : $0 }
        }
    }

    mutating func rename(_ folder: String, to title: String) {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let index = folders.firstIndex(where: { $0.id == folder }) else { return }
        folders[index].name = String(name.prefix(40))
    }

    mutating func dissolve(_ id: String) {
        folders.removeAll { $0.id == id }
        pins.removeAll { $0 == id }
    }

    mutating func takeOut(_ app: String) {
        guard let i = folders.firstIndex(where: { $0.members.contains(app) }) else { return }
        folders[i].members.removeAll { $0 == app }
        if folders[i].members.count == 1, let last = folders[i].members.first {
            let id = folders.remove(at: i).id
            pins = pins.map { $0 == id ? last : $0 }
        }
    }

    mutating func togglePin(_ id: String) {
        guard visible.contains(id) || folders.contains(where: { $0.id == id }),
              pins.contains(id) || pins.count < LCHomeDock.limit else { return }
        takeOut(id)
        pins = LCHomeDock.toggling(id, in: pins)
    }
}

enum LCHomeTile<Model>: Identifiable {
    case app(LCHomeItem<Model>)
    case folder(LCHomeFolder, [LCHomeItem<Model>])

    var id: String {
        switch self {
        case .app(let item): return item.id
        case .folder(let folder, _): return folder.id
        }
    }
}

struct LCHomeContent<Model> {
    typealias Item = LCHomeItem<Model>
    typealias Tile = LCHomeTile<Model>
    let visible: [Item]
    let placement: LCHomePlacement
    var pins: [String] { placement.pins }
    let dock: [Tile]
    let grid: [Tile]
    let groups: [String: Tile]

    init(_ models: [Model], saved: String, query: String, searching: Bool, showDock: Bool = true,
         folders: String = "[]", visibleID: (Model) -> String?, matches: (Model, String) -> Bool) {
        var ids = Set<String>()
        let apps: [Item] = models.compactMap { app in
            guard let id = visibleID(app), ids.insert(id).inserted else { return nil }
            return Item(model: app, id: id)
        }
        visible = apps
        let state = LCHomePlacement(visible: ids, savedFolders: folders, savedPins: saved)
        placement = state
        let index = Dictionary(uniqueKeysWithValues: apps.map { ($0.id, $0) })
        var byFolder: [String: Tile] = [:]
        var parents: [String: String] = [:]
        for folder in state.folders {
            byFolder[folder.id] = .folder(folder, folder.members.compactMap { index[$0] })
            for member in folder.members { parents[member] = folder.id }
        }
        groups = byFolder
        dock = showDock ? state.pins.compactMap { byFolder[$0] ?? index[$0].map(Tile.app) } : []
        if searching {
            let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
            grid = apps.filter { term.isEmpty || matches($0.model, term) }.map(Tile.app)
        } else {
            grid = apps.compactMap { app in
                let id = parents[app.id] ?? app.id
                if showDock && state.pins.contains(id) { return nil }
                if case let .folder(folder, _)? = byFolder[id] {
                    return folder.members.first == app.id ? byFolder[id] : nil
                }
                return .app(app)
            }
        }
    }
}
