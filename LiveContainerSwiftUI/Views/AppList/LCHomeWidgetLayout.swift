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
        [widget] + widgets.filter { $0.id != widget.id }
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

        func indices(columns: Int) -> [Int] {
            (row..<(row + height)).flatMap { r in
                (column..<(column + width)).map { r * columns + $0 }
            }
        }

        // Integrate with icon centers, leaving the same gap to adjacent
        // icons. Small and large widgets keep a square face on tall phones.
        func frame(in rect: CGRect, layout: LCHomeLayout, margin: CGFloat, top: CGFloat, rtl: Bool) -> CGRect {
            let step = max(1, rect.width - 2 * margin) / CGFloat(layout.columns)
            let x = margin + (CGFloat(column) + CGFloat(width) / 2) * step
            let extensionWidth: CGFloat = width == 2 && layout.columns == 4 ? min(10, step * 0.10) : 0
            let cellWidth = CGFloat(width - 1) * step + min(step, layout.icon + extensionWidth)
            let cellHeight = CGFloat(height - 1) * layout.rowHeight + layout.icon
            let h = min(cellWidth, cellHeight)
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
