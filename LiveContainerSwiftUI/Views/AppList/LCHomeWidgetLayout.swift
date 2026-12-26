// Widget positions are independent of the installed app order and folder
// identifiers. No host paths or guest data go into the widget store.
import Foundation
#if os(macOS)
import CoreGraphics
#endif

// All three hands share a sample of civil time. Absolute phases survive
// a missing frame, a suspended scene, and a change of time zone.
struct LCHomeClockPhase {
    let second: CGFloat
    let minute: CGFloat
    let hour: CGFloat

    init(_ date: Date, calendar: Calendar) {
        let local = calendar.dateComponents([.hour, .minute, .second, .nanosecond], from: date)
        second = CGFloat(local.second ?? 0) + CGFloat(local.nanosecond ?? 0) / 1_000_000_000
        minute = CGFloat(local.minute ?? 0) + second / 60
        hour = CGFloat((local.hour ?? 0) % 12) + minute / 60
    }
}

struct LCHomeWidget: Identifiable, Codable, Equatable {
    enum Face: String, Codable, CaseIterable {
        case clock, simple, square, digital, city, citySimple, citySquare, cityDigital, world, calendar, date
        var isCity: Bool { self == .city || self == .citySimple || self == .citySquare || self == .cityDigital }
        var isCalendar: Bool { self == .calendar || self == .date }
    }
    enum Size: String, Codable, CaseIterable { case small, medium, large }
    static let corner: CGFloat = 0.139
    static let defaultCity = "America/Los_Angeles"
    static let cities = [defaultCity, "America/New_York", "America/Sao_Paulo", "Atlantic/Azores",
                         "Europe/Lisbon", "Europe/London", "Europe/Madrid", "Europe/Paris",
                         "Asia/Dubai", "Asia/Kolkata", "Asia/Shanghai", "Asia/Tokyo", "Australia/Sydney"]
    static func cityName(_ zone: String) -> String {
        String(zone.split(separator: "/").last ?? "").replacingOccurrences(of: "_", with: " ")
    }
    let id: String
    var cityIdentifier: String?
    var face: Face
    var size: Size
    var page: Int
    var column: Int
    var row: Int

    // Keep the grid identity stable as a stack turns. Optional keys allow
    // v1 widgets to decode without a migration or a second layout store.
    struct Card: Codable, Equatable {
        var face: Face
        var city: String?
    }
    var behind: [Card]?
    var stackIndex: Int?
    var count: Int { 1 + (behind?.count ?? 0) }
    var index: Int { min(count - 1, max(0, stackIndex ?? 0)) }
    private var cards: [Card] { [Card(face: face, city: cityIdentifier)] + (behind ?? []) }

    func turning(_ direction: Int) -> Self {
        guard count > 1 else { return self }
        var copy = self
        var deck = cards
        if direction > 0 { let first = deck.removeFirst(); deck.append(first) }
        else { let last = deck.removeLast(); deck.insert(last, at: 0) }
        copy.face = deck[0].face
        copy.cityIdentifier = deck[0].city
        copy.behind = Array(deck.dropFirst())
        copy.stackIndex = (index + (direction > 0 ? 1 : count - 1)) % count
        return copy
    }

    func accepts(_ other: Self) -> Bool {
        id != other.id && size == other.size && page == other.page &&
            row == other.row && column == other.column && count + other.count <= 10
    }

    func placing(on target: Self) -> Self {
        guard target.accepts(self) else { return self }
        var result = self
        result.behind = (behind ?? []) + target.cards
        result.stackIndex = count + target.count - 1
        return result
    }

    // Removing the visible card reveals the next face. Detaching it makes
    // a separate tile and keeps the remaining stack in its original slot.
    func removingFront(in widgets: [Self], detach: Bool = false) -> [Self] {
        let rest = widgets.filter { $0.id != id }
        guard count > 1 else { return rest }
        var next = turning(1)
        next.behind = count == 2 ? nil : Array(cards.dropFirst(2))
        next.stackIndex = count == 2 ? nil : index % (count - 1)
        guard detach else { return [next] + rest }
        var free = Self(face, size: size, page: page, column: column, row: row)
        free.cityIdentifier = cityIdentifier
        return [next] + rest + [free]
    }

    init(_ face: Face, size: Size = .small, page: Int = 0, column: Int = 0, row: Int = 0) {
        self.id = "widget/" + UUID().uuidString
        self.face = face
        self.size = size
        self.page = page
        self.column = column
        self.row = row
    }

    static func decode(_ data: Data?) -> [Self] {
        guard let data, let objects = try? JSONSerialization.jsonObject(with: data) as? [Any] else { return [] }
        var seen = Set<String>()
        return objects.compactMap { object in
            guard let map = object as? [String: Any],
                  let bytes = try? JSONSerialization.data(withJSONObject: map),
                  let w = try? JSONDecoder().decode(Self.self, from: bytes),
                  w.id.hasPrefix("widget/"), seen.insert(w.id).inserted else { return nil }
            return w
        }
    }

    // Most recent move wins. Resolve collisions from the actual layout on
    // save only. A transient rotation must not rewrite the portrait layout.
    static func placing(_ widget: Self, in widgets: [Self]) -> [Self] {
        let origin = widgets.first { $0.id == widget.id }
        let others = widgets.filter { $0.id != widget.id }.map { peer -> Self in
            guard let origin, origin.size == widget.size, peer.accepts(widget) else { return peer }
            var displaced = peer
            displaced.page = origin.page
            displaced.row = origin.row
            displaced.column = origin.column
            return displaced
        }
        return [widget] + others
    }
}

struct LCHomeWidgetGrid {
    struct Spot: Equatable {
        var page: Int
        var row: Int
        var column: Int
        let width: Int
        let height: Int
        var cells: Int { width * height }

        func centered(_ point: CGPoint, in frame: CGRect, retaining: Bool) -> Bool {
            let fraction: CGFloat = retaining ? 0.38 : 0.26
            return abs(point.x - frame.midX) < fraction * frame.width &&
                   abs(point.y - frame.midY) < fraction * frame.height
        }

        func indices(columns: Int) -> [Int] {
            (row..<(row + height)).flatMap { r in
                (column..<(column + width)).map { r * columns + $0 }
            }
        }

        // Integrate with icon centers, leaving the same gap to adjacent
        // icons. Small and large widgets keep a square face on tall phones.
        func frame(in rect: CGRect, layout: LCHomeLayout, margin: CGFloat, top: CGFloat, rtl: Bool) -> CGRect {
            let step = max(1, rect.width - 2 * margin) / CGFloat(layout.columns)
            let paired = width == 2 && layout.columns == 4
            let nudge = paired ? min(1.5, step * 0.015) * (column == 0 ? 1 : -1) : 0
            let x = margin + (CGFloat(column) + CGFloat(width) / 2) * step + nudge
            let extensionWidth: CGFloat = paired ? min(10, step * 0.10) : 0
            let cellWidth = CGFloat(width - 1) * step + min(step, layout.icon + extensionWidth)
            let cellHeight = CGFloat(height - 1) * layout.rowHeight + layout.icon
            // The caption gap leaves two points of vertical clearance on
            // either side of the icon pair, even between row-height steps.
            let clearance: CGFloat = paired ? min(2, max(0, layout.rowHeight - layout.icon - 30)) : 0
            let h = min(cellWidth, cellHeight + clearance)
            let w = width == height ? h : cellWidth
            return CGRect(x: (rtl ? rect.maxX - x : rect.minX + x) - w / 2,
                          y: rect.minY + top + CGFloat(row) * layout.rowHeight + (cellHeight - h) / 2,
                          width: w, height: h)
        }
    }

    let layout: LCHomeLayout
    let spots: [String: Spot]
    private let occupied: [Int: Set<Int>]
    let pages: Int
    let reserved: Int

    static func span(_ size: LCHomeWidget.Size, in layout: LCHomeLayout) -> (Int, Int) {
        (min(layout.columns, size == .small ? 2 : 4), min(layout.rows, size == .large ? 4 : 2))
    }

    init(_ widgets: [LCHomeWidget], layout: LCHomeLayout, itemCount: Int) {
        self.layout = layout
        var blocks = [Int: Set<Int>]()
        var placed: [String: Spot] = [:]
        var reserved = 0
        var last = 0
        let capacity = layout.capacity
        for widget in widgets where placed[widget.id] == nil {
            let (w, h) = Self.span(widget.size, in: layout)
            let maxRow = layout.rows - h, maxCol = layout.columns - w
            let row = min(maxRow, max(0, widget.row)), col = min(maxCol, max(0, widget.column))
            // Do not generate intermediate empty pages for corrupt saved
            // values or after removing a large number of apps.
            var page = max(0, min(widget.page, max(last, (itemCount + reserved + min(1, capacity - 1)) / capacity)))
            var candidates: [(Int, Int)] = []
            for r in 0...maxRow {
                let strideWidth = layout.columns == 4 && w == 2 ? 2 : 1
                for c in stride(from: 0, through: maxCol, by: strideWidth) { candidates.append((r, c)) }
            }
            candidates.sort { a, b in
                let da = abs(a.0 - row) + abs(a.1 - col)
                let db = abs(b.0 - row) + abs(b.1 - col)
                if da != db { return da < db }
                return a.0 == b.0 ? a.1 < b.1 : a.0 < b.0
            }
            find: while true {
                for (r, c) in candidates {
                    let spot = Spot(page: page, row: r, column: c, width: w, height: h)
                    let cells = spot.indices(columns: layout.columns)
                    if let busy = blocks[page], !busy.isDisjoint(with: cells) { continue }
                    blocks[page, default: []].formUnion(cells)
                    placed[widget.id] = spot
                    reserved += spot.cells
                    last = max(last, page)
                    break find
                }
                page += 1
            }
        }
        self.spots = placed
        self.occupied = blocks
        self.reserved = reserved
        self.pages = max(last + 1, layout.pages(for: itemCount + reserved))
    }

    // A moved widget wins its slot. Remember the resulting positions of
    // displaced neighbours too, so another move cannot undo the previous one.
    func resolved(_ widgets: [LCHomeWidget]) -> [LCHomeWidget] {
        widgets.map { saved in
            guard let spot = spots[saved.id] else { return saved }
            var item = saved
            item.page = spot.page
            item.column = spot.column
            item.row = spot.row
            return item
        }
    }

    func free(_ page: Int) -> [Int] {
        let used = occupied[page] ?? []
        return (0..<layout.capacity).filter { !used.contains($0) }
    }

    func start(on page: Int) -> Int {
        page * layout.capacity - occupied.reduce(0) { $0 + ($1.key < page ? $1.value.count : 0) }
    }

    func slice<T>(_ apps: [T], page: Int) -> ArraySlice<T> {
        apps.dropFirst(start(on: page)).prefix(layout.capacity - (occupied[page]?.count ?? 0))
    }

    // Only the final page carries the pair of command tiles, unless
    // one physical cell per page is all that fits.
    func commandPage(apps: Int, buttons: Int) -> Int {
        let last = pages - 1
        let available = free(last).count - max(0, apps - start(on: last))
        return available >= min(buttons, layout.capacity) ? last : last + 1
    }

    static func snap(_ widget: LCHomeWidget, center: CGPoint, in rect: CGRect, layout: LCHomeLayout,
                     margin: CGFloat, top: CGFloat, page: Int, rtl: Bool,
                     previous: LCHomeWidget? = nil) -> LCHomeWidget {
        var result = widget
        let (w, h) = span(widget.size, in: layout)
        let step = max(1, rect.width - 2 * margin) / CGFloat(layout.columns)
        let x = (rtl ? rect.maxX - center.x : center.x - rect.minX) - margin
        let y = center.y - rect.minY - top - layout.icon / 2
        // Keep the preview still across small reversals at the half-cell
        // line. Do not retain coordinates when crossing to another page.
        let samePage = previous?.id == widget.id && previous?.page == page
        func nearest(_ coordinate: CGFloat, _ old: Int?) -> Int {
            if samePage, let old, abs(coordinate - CGFloat(old)) < 0.58 { return old }
            return Int(coordinate.rounded())
        }
        // On the phone a small widget occupies the left or right pair.
        // Apply the dead band in units of *legal* landing positions.
        let strideWidth = layout.columns == 4 && w == 2 ? 2 : 1
        let coordinate = (x / step - CGFloat(w) / 2) / CGFloat(strideWidth)
        let column = nearest(coordinate, previous.map { $0.column / strideWidth }) * strideWidth
        let row = nearest(y / layout.rowHeight - CGFloat(h - 1) / 2, previous?.row)
        result.column = min(layout.columns - w, max(0, column))
        result.row = min(layout.rows - h, max(0, row))
        result.page = page
        return result
    }
}
