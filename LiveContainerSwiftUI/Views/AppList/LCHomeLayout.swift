// LiveContainer Home • 2026-12-17
// Pure layout and Dock rules. Also compiled by the standalone tests.
import Foundation
#if os(macOS)
// The command-line test runner does not link UIKit's CoreGraphics overlay.
import CoreGraphics
#endif

struct LCHomeLayout: Equatable {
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

    func pageKeepingFirstItem(_ page: Int, previousCapacity: Int, count: Int) -> Int {
        min(max(0, page) * max(1, previousCapacity) / capacity, pages(for: count) - 1)
    }

    func pages(for count: Int) -> Int {
        max(1, (max(0, count) + capacity - 1) / capacity)
    }

    func slice<T>(_ apps: [T], page: Int) -> ArraySlice<T> {
        guard page >= 0, page < pages(for: apps.count) else { return apps.prefix(0) }
        return apps.dropFirst(page * capacity).prefix(capacity)
    }
}

// The menu tiles are a suffix of the displayed grid only. They never enter
// the stored app order, the Dock, a folder, a drag source or search results.
enum LCHomeCommand: String, CaseIterable {
    case add, more
}

struct LCHomePages {
    let total: Int
    let visible: [Int]
    var count: Int { visible.count }

    // The pager deals in visible pages. Grid slots, widgets and commands
    // always use the physical index, even while a page is hidden.
    func physical(_ index: Int) -> Int { visible[min(max(0, index), count - 1)] }
    let itemCount: Int
    private let capacity: Int
    private let commands: [LCHomeCommand]

    init(layout: LCHomeLayout, apps: Int, primary: Bool, searching: Bool, grid: LCHomeWidgetGrid? = nil, hidden: Set<Int> = []) {
        let buttons: [LCHomeCommand] = searching ? [] : (primary ? [.add, .more] : [.more])
        commands = buttons
        capacity = layout.capacity
        itemCount = apps + buttons.count + (grid?.reserved ?? 0)
        if let grid, !buttons.isEmpty, grid.reserved > 0 {
            total = grid.commandPage(apps: apps, buttons: buttons.count)
                + (buttons.count + layout.capacity - 1) / layout.capacity
        } else {
            total = layout.pages(for: itemCount)
        }
        let included = (0..<total).filter { !hidden.contains($0) }
        visible = included.isEmpty ? [0] : included
    }

    // Keep both menus together when the preceding page has one spare cell.
    // Even a single-cell split view must still provide access to both menus.
    func commands(on page: Int) -> ArraySlice<LCHomeCommand> {
        let first = total - (commands.count + capacity - 1) / capacity
        guard page >= first, page < total else { return [] }
        return commands.dropFirst((page - first) * capacity).prefix(capacity)
    }

    // On large libraries a sliding window of dots avoids a screen-wide pill.
    func dots(around page: Int) -> Range<Int> {
        let first = max(0, min(page - 3, count - 7))
        return first..<min(count, first + 7)
    }
}

struct LCHomeDockMetrics {
    let width: CGFloat
    let height: CGFloat
    let icon: CGFloat
    let inset: CGFloat
    let bottomPadding: CGFloat
    let gap: CGFloat
    var radius: CGFloat { height * 0.41 }

    init(width available: CGFloat, safeBottom: CGFloat, compact: Bool, style: LCHomeLauncherStyle = .classic) {
        let screen = max(0, available)
        let glass = style == .glass && !compact
        let baseMargin = min(16, (screen * 0.033).rounded())
        let margin = glass ? min(19, (screen * 0.042).rounded()) : baseMargin
        width = max(0, min(compact ? 366 : 462, screen - 2 * margin))
        let baseInset = min(5, (screen * 0.0093).rounded())
        inset = glass ? min(7, (screen * 0.015).rounded(), max(3, (screen - 288) / 2 - margin)) : baseInset
        let slot = (width - 2 * inset) / CGFloat(LCHomeDock.limit)
        icon = min(compact ? 46 : 68, max(44, (slot * (glass ? 0.72 : 0.65)).rounded()), max(0, slot - 4))
        height = icon + (compact ? 14 : (icon * (glass ? 0.60 : 0.65)).rounded())
        // Budget the same footer height for either material. Changing the
        // appearance must not cost an entire grid row on a shorter phone.
        let baseSlot = (min(462, screen - 2 * baseMargin) - 2 * baseInset) / CGFloat(LCHomeDock.limit)
        let baseIcon = min(68, max(44, (baseSlot * 0.65).rounded()), max(0, baseSlot - 4))
        let baseHeight = baseIcon + (baseIcon * 0.65).rounded()
        gap = compact ? 3 : max(3, (baseIcon * 0.25).rounded() + (baseHeight - height) / 2)

        // The parent already excludes the bottom safe area. Reclaim only the
        // part above the home indicator, never space used by a visible tab bar.
        if safeBottom > 0 && safeBottom <= 40 {
            bottomPadding = max(-10, min(0, 24 - safeBottom))
        } else {
            bottomPadding = compact ? 4 : (safeBottom > 40 ? 6 : 12)
        }
    }

    func gridMargin(screenWidth: CGFloat) -> CGFloat {
        if screenWidth >= 700 { return 34 }
        if screenWidth > 500 { return 12 }
        return min(max(0, (screenWidth - 288) / 2), max(12, (screenWidth - width) / 2 + inset))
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

// A rolling week, measured at the instant Spotlight opens. Never include a
// display name, search string, URL or the name of a data container.
enum LCHomeLaunchHistory {
    private static let key = "LCHomeLaunches.v1"
    static let week: TimeInterval = 7 * 24 * 60 * 60

    private static func recent(at time: TimeInterval, defaults: UserDefaults) -> [String: [TimeInterval]] {
        let saved = defaults.dictionary(forKey: key) as? [String: [TimeInterval]] ?? [:]
        var result: [String: [TimeInterval]] = [:]
        for (id, dates) in saved {
            let recent = dates.filter { $0 > time - week && $0 <= time }
            if !recent.isEmpty { result[id] = recent }
        }
        return result
    }

    static func record(_ id: String, at date: Date = Date(), defaults: UserDefaults = .standard) {
        let time = date.timeIntervalSince1970
        guard !id.isEmpty, time.isFinite else { return }
        var entries = recent(at: time, defaults: defaults)
        entries[id, default: []].append(time)
        defaults.set(entries, forKey: key)
    }

    static func suggestions<Model>(_ visible: [LCHomeItem<Model>], at date: Date = Date(),
                                   defaults: UserDefaults = .standard) -> [LCHomeItem<Model>] {
        let entries = recent(at: date.timeIntervalSince1970, defaults: defaults)
        let order = visible.indices.sorted { lhs, rhs in
            let a = entries[visible[lhs].id] ?? []
            let b = entries[visible[rhs].id] ?? []
            if a.count != b.count { return a.count > b.count }
            let left = a.max() ?? 0
            let right = b.max() ?? 0
            return left == right ? lhs < rhs : left > right
        }
        return order.prefix(8).map { visible[$0] }
    }
}

// A folder owns references to installations, never paths to their data containers.
// Its first member anchors the folder to the drop target in the user's sort order.
struct LCHomeFolder: Codable, Equatable, Identifiable {
    let id: String
    var name: String
    var members: [String]
}

// Folder geometry depends only on the available display, never on a draft
// name or the number of app icons. A short landscape window uses fewer rows.
struct LCHomeFolderMetrics {
    let width: CGFloat
    let height: CGFloat
    let side: CGFloat
    let top: CGFloat
    let titleY: CGFloat
    let titleHeight: CGFloat
    let rows: Int
    let rowHeight: CGFloat
    let columns: Int
    var capacity: Int { rows * columns }
    var horizontalPadding: CGFloat { width * 0.052 }
    var verticalPadding: CGFloat { min(width * 0.105, max(8, rowHeight * 0.34)) }

    init(size: CGSize, safeTop: CGFloat = 0, safeBottom: CGFloat = 0) {
        let w = max(0, size.width)
        let h = max(0, size.height)
        let short = h < 485
        let box = min(410, w * (w < 365 ? 0.84 : 0.77), max(180, h * 0.76))
        width = box
        columns = box < 202 ? 2 : 3
        titleHeight = min(short ? 44 : 58, max(42, box / 6))
        let maxHeight = max(1, h - titleHeight - (short ? 24 : 56))
        let available = min(box * 1.095, maxHeight)
        rows = available >= 268 ? 3 : (available >= 192 ? 2 : 1)
        height = available
        rowHeight = (available - min(box * 0.105, available * 0.11) - 21) / CGFloat(rows)
        side = max(32, min(76, box * 0.194, rowHeight - 23))
        // Restore optical centering on phones with an asymmetric safe area.
        let center = h / 2 + (safeBottom - safeTop) / 2
        top = max(titleHeight + (short ? 12 : 32), min(h - available - 6, center - available / 2))
        let preferred = 0.185 * (h + safeTop + safeBottom) - safeTop
        titleY = max(titleHeight / 2 + 3, min(top - titleHeight / 2 - 6, max(preferred, top * 0.46)))
    }

    func pages(for count: Int) -> Int { max(1, (count + capacity - 1) / capacity) }
    func slice<T>(_ apps: [T], page: Int) -> ArraySlice<T> {
        apps.dropFirst(max(0, page) * capacity).prefix(capacity)
    }
}

// Sample a fixed time, never an accumulated frame count. A paused or
// dismantled tile has no pending animation which can revive on a new page.
struct LCHomeRock {
    let degrees: Double
    let rise: CGFloat

    init(moving: Bool, seed: UInt, time: TimeInterval) {
        guard moving else { degrees = 0; rise = 0; return }
        let rotation = time + Double((seed >> 2) % 16) * 0.008
        let lift = time + Double((seed >> 6) % 16) * 0.009
        degrees = (seed & 1 == 0 ? 2.08 : -2.08) * sin(rotation * .pi / 0.128)
        rise = CGFloat((seed & 2 == 0 ? 0.46 : -0.46) * sin(lift * .pi / 0.142))
    }
}

// One geometry for preview, landing and the live folder, including RTL.
enum LCHomeFolderMotion {
    // Seconds, not frames. The last part of the expansion is a short settle.
    static let open = 0.395
    static let close = 0.255
    static let titleHold = 0.48
    static let hover = 0.090
    static let fold = 0.91
    static let landing = 0.285
    static let vacancy = 0.060

    // Keep the original contact offset even for a grip at the corner.
    // Aim and draw the drag with the same center.
    static func center(origin: CGPoint, start: CGPoint, touch: CGPoint) -> CGPoint {
        CGPoint(x: origin.x + touch.x - start.x, y: origin.y + touch.y - start.y - 5)
    }

    static func pageCount(occupied: Int, editing: Bool) -> Int {
        max(1, occupied) + (editing ? 1 : 0)
    }

    static func thumbnail(_ index: Int, in box: CGRect, rtl: Bool) -> CGRect {
        let w = box.width
        let i = min(8, max(0, index))
        let col = rtl ? 2 - i % 3 : i % 3
        return CGRect(x: box.minX + w * (0.1484375 + 0.25 * CGFloat(col)),
                      y: box.minY + w * (0.1484375 + 0.25 * CGFloat(i / 3)),
                      width: w * 0.203125, height: w * 0.203125)
    }

    // Center entry and escape have distinct radii. A few points of hand
    // motion must not replace a confirmed folder with an insertion gap.
    static func captures(dx: CGFloat, dy: CGFloat, hovering: Bool) -> Bool {
        let x: CGFloat = hovering ? 0.425 : 0.375
        let y: CGFloat = hovering ? 0.56 : 0.46
        return abs(dx) <= x && abs(dy) <= y
    }
}

enum LCHomeZone: Equatable {
    case grid, dock, folder(String)
}
enum LCHomeEdge: Equatable { case before, after, at }
enum LCHomeDrop: Equatable {
    case group(String)
    case move(LCHomeZone, String?, LCHomeEdge)
    case takeOut(String)

    // The middle of an icon groups two apps. The sides provide insertion
    // targets. A folder is always moved, never nested in another folder.
    static func resolve(source: String, from origin: LCHomeZone, onto target: String,
                        in zone: LCHomeZone, fraction: CGFloat, dy: CGFloat = 0, hovering: Bool = false) -> Self? {
        guard target != source else { return nil }
        switch (origin, zone) {
        case let (.folder(a), .folder(b)) where a == b: break
        case (.folder, _), (_, .folder): return nil
        default:
            if !source.hasPrefix("folder/"),
               LCHomeFolderMotion.captures(dx: fraction - 0.5, dy: dy, hovering: hovering) {
                return .group(target)
            }
        }
        return .move(zone, target, LCHomeSlots.boundary(fraction: fraction) ?? .at)
    }
}

// This is the unanimated grid. Hit tests must never chase a moving view.
// The same insertion rule drives both the live vacancy and the saved order.
struct LCHomeSlots {
    let ids: [String]
    let columns: Int
    let rowHeight: CGFloat
    let side: CGFloat
    let inset: CGFloat
    var top: CGFloat = 0
    var page: Int = 0
    var suffix: [String] = []
    // Widget cells are absent from this ordered list. Grid hit-testing and
    // reflow use the exact same slots as the rendered tiles.
    var freeCells: [Int]? = nil

    static func boundary(fraction: CGFloat) -> LCHomeEdge? {
        if fraction < 0.23 { return .before }
        if fraction > 0.77 { return .after }
        return nil
    }

    func frame(_ index: Int, in rect: CGRect, rtl: Bool) -> CGRect {
        let index = freeCells.map { cells in
            cells.indices.contains(index) ? cells[index] : (cells.last ?? 0) + 1
        } ?? index
        let step = (rect.width - 2 * inset) / CGFloat(columns)
        let x = inset + (CGFloat(index % columns) + 0.5) * step
        let y = top + CGFloat(index / columns) * rowHeight
        return CGRect(x: (rtl ? rect.maxX - x : rect.minX + x) - side / 2,
                      y: rect.minY + y, width: side, height: side)
    }

    func inserting(_ source: String, near target: String?, edge: LCHomeEdge, fromEarlierPage: Bool) -> [String] {
        let items = fromEarlierPage ? [source] + ids : ids
        let result = LCHomePlacement.inserting(source, into: items, near: target, edge: edge)
        return Array(result.dropFirst(fromEarlierPage ? 1 : 0))
    }

    // After committing a group the source vanishes and later cells close
    // the gap. Start every surviving sibling at its *displayed* location,
    // including the fixed commands, then spring its offset back to zero.
    func groupOffsets(displayed: [String], source: String, target: String, stacked: Set<String> = [], earlier: Bool,
                      in rect: CGRect, rtl: Bool) -> [String: CGSize] {
        let before = displayed + suffix
        let after = ids.filter { $0 != source && !stacked.contains($0) } + suffix
        var result: [String: CGSize] = [:]
        for (i, id) in after.enumerated() where id != target {
            let j = i - (earlier ? 1 : 0)
            guard j >= 0, let old = before.firstIndex(of: id), j != old else { continue }
            let a = frame(old, in: rect, rtl: rtl), b = frame(j, in: rect, rtl: rtl)
            result[id] = CGSize(width: a.midX - b.midX, height: a.midY - b.midY)
        }
        return result
    }

    func offsets(for order: [String], source: String, in rect: CGRect, rtl: Bool) -> [String: CGSize] {
        var result: [String: CGSize] = [:]
        let current = ids + suffix
        for (i, id) in (order + suffix).enumerated() where id != source {
            guard let j = current.firstIndex(of: id), i != j else { continue }
            let a = frame(j, in: rect, rtl: rtl)
            let b = frame(i, in: rect, rtl: rtl)
            result[id] = CGSize(width: b.midX - a.midX, height: b.midY - a.midY)
        }
        return result
    }
}

// Decode once per load. A single value is published per completed gesture.
struct LCHomeSavedLayout: Equatable {
    var folders: [LCHomeFolder]
    var pins: [String]
    var order: [String]

    init(folders: [LCHomeFolder], pins: [String], order: [String]) {
        self.folders = folders
        self.pins = pins
        self.order = order
    }

    init(folders: String, pins: String, order: String = "[]") {
        let decoder = JSONDecoder()
        self.folders = (try? decoder.decode([LCHomeFolder].self, from: Data(folders.utf8))) ?? []
        self.pins = (try? decoder.decode([String].self, from: Data(pins.utf8))) ?? []
        self.order = (try? decoder.decode([String].self, from: Data(order.utf8))) ?? []
    }
}

struct LCHomePlacement: Equatable {
    private let visible: Set<String>
    private(set) var folders: [LCHomeFolder] = []
    private(set) var pins: [String] = []

    private(set) var order: [String] = []
    var saved: LCHomeSavedLayout { .init(folders: folders, pins: pins, order: order) }

    init(visible: Set<String>, savedFolders: String, savedPins: String, savedOrder: String = "[]") {
        self.init(visible: visible, saved: .init(folders: savedFolders, pins: savedPins, order: savedOrder))
    }

    init(visible: Set<String>, saved: LCHomeSavedLayout) {
        self.visible = visible
        var used = Set<String>()
        var seen = Set<String>()
        var replacements: [String: String] = [:]
        for var folder in saved.folders {
            guard folder.id.hasPrefix("folder/"), !visible.contains(folder.id),
                  seen.insert(folder.id).inserted else { continue }
            // Preserve an intentional single-member folder. Keep filtering
            // larger groups that shrink to one because an app is hidden.
            let single = folder.members.count == 1
            var within = Set<String>()
            folder.members = folder.members.filter { visible.contains($0) && !used.contains($0) && within.insert($0).inserted }
            if folder.members.isEmpty || (!single && folder.members.count == 1) {
                replacements[folder.id] = folder.members.first
                continue
            }
            used.formUnion(folder.members)
            folders.append(folder)
        }
        let roots = visible.subtracting(used).union(folders.map(\.id))
        func clean(_ ids: [String]) -> [String] {
            var seen = Set<String>()
            return ids.compactMap { id in
                let item = replacements[id] ?? id
                return roots.contains(item) && seen.insert(item).inserted ? item : nil
            }
        }
        pins = Array(clean(saved.pins).prefix(LCHomeDock.limit))
        order = clean(saved.order)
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
            order.removeAll { $0 == source }
            pins.removeAll { $0 == source }
        } else if visible.contains(target), containing(target) == nil {
            let id = "folder/" + UUID().uuidString
            folders.append(LCHomeFolder(id: id, name: defaultName, members: [target, source]))
            pins.removeAll { $0 == source }
            pins = pins.map { $0 == target ? id : $0 }
            order = order.filter { $0 != source }.map { $0 == target ? id : $0 }
        }
    }

    mutating func rename(_ folder: String, to title: String) {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let index = folders.firstIndex(where: { $0.id == folder }) else { return }
        folders[index].name = String(name.prefix(128))
    }

    mutating func dissolve(_ id: String) {
        guard let index = folders.firstIndex(where: { $0.id == id }) else { return }
        let members = folders.remove(at: index).members
        if let position = order.firstIndex(of: id) {
            order.replaceSubrange(position...position, with: members)
        }
        pins.removeAll { $0 == id }
    }

    mutating func takeOut(_ app: String) {
        guard let i = folders.firstIndex(where: { $0.members.contains(app) }) else { return }
        if let position = order.firstIndex(of: folders[i].id) {
            order.insert(app, at: position + 1)
        }
        folders[i].members.removeAll { $0 == app }
        if folders[i].members.isEmpty {
            let id = folders.remove(at: i).id
            pins.removeAll { $0 == id }
            order.removeAll { $0 == id }
        }
    }

    // A folder created or enlarged in this edit can be undone by dragging
    // its contents back out. Replace the folder in situ, including in the Dock.
    mutating func unwrap(_ id: String) {
        guard let i = folders.firstIndex(where: { $0.id == id }), folders[i].members.count == 1,
              let remaining = folders[i].members.first else { return }
        order = order.map { $0 == id ? remaining : $0 }
        pins = pins.map { $0 == id ? remaining : $0 }
        folders.remove(at: i)
    }

    static func inserting(_ source: String, into ids: [String], near target: String?, edge: LCHomeEdge) -> [String] {
        guard target != source else { return ids }
        var result = ids.filter { $0 != source }
        if let target {
            guard let index = result.firstIndex(of: target) else { return ids }
            let position = edge == .at ? (ids.firstIndex(of: target) ?? index) : index + (edge == .after ? 1 : 0)
            result.insert(source, at: min(position, result.count))
        } else {
            result.append(source)
        }
        return result
    }

    mutating func move(_ source: String, to zone: LCHomeZone, near target: String?,
                       edge: LCHomeEdge, roots: [String], showDock: Bool = true) {
        guard source != target else { return }
        switch zone {
        case .folder(let id):
            guard let i = folders.firstIndex(where: { $0.id == id }),
                  folders[i].members.contains(source) else { return }
            let members = folders[i].members
            let moved = Self.inserting(source, into: members, near: target, edge: edge)
            guard members != moved else { return }
            // The folder must not jump to the new first member's old position.
            if members.first != moved.first { order = roots }
            folders[i].members = moved
        case .grid:
            guard roots.contains(source), target.map({ roots.contains($0) }) ?? true else { return }
            if showDock { pins.removeAll { $0 == source } }
            order = Self.inserting(source, into: roots, near: target, edge: edge)
        case .dock:
            guard showDock, roots.contains(source), pins.contains(source) || pins.count < LCHomeDock.limit else { return }
            pins = Self.inserting(source, into: pins, near: target, edge: edge)
        }
    }

    // A drag out of a folder remains a preview until release. Save the
    // extraction and the destination together. Established singletons survive.
    mutating func drop(_ source: String, action: LCHomeDrop, roots: [String],
                       showDock: Bool, defaultName: String) {
        let parent = containing(source)
        var grid = roots
        if let parent {
            switch action {
            case .move(.folder, _, _): break
            case .group(let id) where id == parent.id: return
            case .move(.dock, _, _) where !showDock || pins.count >= LCHomeDock.limit: return
            case .takeOut(let id) where id != parent.id: return
            default:
                guard roots.contains(parent.id) else { return }
                if case .move(_, let id?, _) = action, !roots.contains(id) { return }
                if case .group(let id) = action, !roots.contains(id) { return }
                order = roots
                takeOut(source)
                grid = order
                // Removing the final member already put it in this slot.
                if case .move(.grid, let id, _) = action, id == parent.id, parent.members.count == 1 { return }
            }
        }
        switch action {
        case .group(let target):
            guard grid.contains(target), grid.contains(source) else { return }
            order = grid
            group(source, onto: target, defaultName: defaultName)
        case .move(let zone, let target, let edge):
            move(source, to: zone, near: target, edge: edge, roots: grid, showDock: showDock)
        case .takeOut: break
        }
    }

    mutating func togglePin(_ id: String) {
        guard visible.contains(id) || folders.contains(where: { $0.id == id }),
              pins.contains(id) || pins.count < LCHomeDock.limit else { return }
        takeOut(id)
        pins = LCHomeDock.toggling(id, in: pins)
    }

    // A stack can contain only apps from the same surface. Build a single
    // complete result so a failed drop cannot extract half the selection.
    mutating func dropStack(_ ids: [String], action: LCHomeDrop, roots: [String],
                            showDock: Bool, defaultName: String, edited: inout Set<String>) {
        guard let first = ids.first, Set(ids).count == ids.count else { return }
        let parent = containing(first)?.id
        let multi = ids.count > 1
        if multi {
            guard ids.allSatisfy({ visible.contains($0) && containing($0)?.id == parent }) else { return }
            switch action {
            case .move(.dock, _, _): return
            case .group(let target) where ids.contains(target) || target == parent: return
            case .move(_, let target?, _) where ids.contains(target): return
            default: break
            }
        }
        var result = self
        var current = roots
        var next = action
        var grouped: String?
        for id in ids {
            result.drop(id, action: next, roots: current, showDock: showDock, defaultName: defaultName)
            if !result.order.isEmpty { current = result.order }
            switch action {
            case .group:
                guard let destination = result.containing(id)?.id, destination != parent else { return }
                grouped = destination
                next = .group(destination)
            case .move(let zone, _, _):
                if multi {
                    if case .grid = zone, !result.order.contains(id) { return }
                    next = .move(zone, id, .after)
                }
            case .takeOut:
                if multi {
                    guard result.containing(id) == nil else { return }
                    next = .move(.grid, id, .after)
                }
            }
        }
        if let parent, edited.contains(parent), result.containing(first)?.id != parent {
            result.unwrap(parent)
        }
        if let grouped { edited.insert(grouped) }
        self = result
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
    let roots: [String]

    init(_ models: [Model], saved: String, query: String, searching: Bool, showDock: Bool = true,
         folders: String = "[]", visibleID: (Model) -> String?, matches: (Model, String) -> Bool) {
        self.init(models, layout: .init(folders: folders, pins: saved), query: query, searching: searching,
                  showDock: showDock, visibleID: visibleID, matches: matches)
    }

    init(_ models: [Model], layout: LCHomeSavedLayout, query: String, searching: Bool, showDock: Bool = true,
         visibleID: (Model) -> String?, matches: (Model, String) -> Bool) {
        var ids = Set<String>()
        let apps: [Item] = models.compactMap { app in
            guard let id = visibleID(app), ids.insert(id).inserted else { return nil }
            return Item(model: app, id: id)
        }
        visible = apps
        let state = LCHomePlacement(visible: ids, saved: layout)
        placement = state
        let index = Dictionary(uniqueKeysWithValues: apps.map { ($0.id, $0) })
        var byFolder: [String: Tile] = [:]
        var parents: [String: String] = [:]
        for folder in state.folders {
            byFolder[folder.id] = .folder(folder, folder.members.compactMap { index[$0] })
            for member in folder.members { parents[member] = folder.id }
        }
        groups = byFolder
        var rootIDs = state.order
        var assigned = Set(rootIDs)
        for app in apps {
            let id = parents[app.id] ?? app.id
            if let parent = parents[app.id], case let .folder(folder, _)? = byFolder[parent],
               folder.members.first != app.id { continue }
            if assigned.insert(id).inserted { rootIDs.append(id) }
        }
        roots = rootIDs
        dock = showDock ? state.pins.compactMap { byFolder[$0] ?? index[$0].map(Tile.app) } : []
        if searching {
            let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
            grid = apps.filter { term.isEmpty || matches($0.model, term) }.map(Tile.app)
        } else {
            grid = rootIDs.compactMap { id in
                if showDock && state.pins.contains(id) { return nil }
                return byFolder[id] ?? index[id].map(Tile.app)
            }
        }
    }
}

enum LCHomeSearchRank {
    // When multiple names start with the typed word they share Top Hit.
    // Preserve the single best result for very broad, one-letter queries.
    static func topCount(_ ranked: [String], query: String) -> Int {
        guard !ranked.isEmpty else { return 0 }
        guard query.count >= 2 else { return 1 }
        return max(1, ranked.prefix(4).prefix { score($0, query: query) <= 1 }.count)
    }

    static func score(_ name: String, query: String) -> Int {
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]
        if name.compare(query, options: options, locale: .current) == .orderedSame { return 0 }
        if name.range(of: query, options: options.union(.anchored), locale: .current) != nil { return 1 }
        return name.localizedStandardContains(query) ? 2 : 3
    }
}
