// Standalone, local clock and calendar. The gallery, drag preview and Home
// use the same drawing at the real destination size, with no widget extension.
import SwiftUI
import UIKit

enum LCHomeWidgetText {
    private final class Resources {}
    static func label(_ key: String, _ fallback: String) -> String {
        Bundle(for: Resources.self).localizedString(forKey: key, value: fallback, table: "HomeWidgets")
    }
    static let add = label("add", "Add Widget")
    static let search = label("search", "Search Widgets")
    static let remove = label("remove", "Remove Widget")
    static let edit = label("edit", "Edit Widget")
    static let resize = label("resize", "Resize Widget")
    static let home = label("home", "Edit Home Screen")
    static let clock = label("clock", "Clock")
    static let calendar = label("calendar", "Calendar")
    static let time = label("time", "Display the current time.")
    static let zones = label("zones", "See the time in four cities around the world.")
    static let today = label("today", "See today’s date at a glance.")
    static let month = label("month", "View the current month with today highlighted.")
    static let top = label("top", "Top Hit")
    static let apps = label("apps", "Apps")
    static let suggestions = label("suggestions", "Suggestions")
    static let open = label("open", "Open")
    static let install = label("install", "Install IPA")
    static let empty = label("empty", "No widgets found")
    static let removeMessage = label("removeMessage", "You can add it again from the widget gallery.")
}

extension LCHomeWidget.Face {
    var provider: String { isCalendar ? LCHomeWidgetText.calendar : LCHomeWidgetText.clock }
    var title: String {
        switch self {
        case .clock: return provider + " I"
        case .simple: return provider + " II"
        case .digital: return LCHomeWidgetText.label("digital", "Digital Clock")
        case .world: return LCHomeWidgetText.label("world", "World Clock")
        case .calendar: return LCHomeWidgetText.label("monthTitle", "Month")
        case .date: return LCHomeWidgetText.label("date", "Today")
        }
    }
    var detail: String {
        switch self {
        case .world: return LCHomeWidgetText.zones
        case .calendar: return LCHomeWidgetText.month
        case .date: return LCHomeWidgetText.today
        default: return LCHomeWidgetText.time
        }
    }
}

extension LCHomeWidget.Size {
    var title: String {
        switch self {
        case .small: return LCHomeWidgetText.label("small", "Small")
        case .medium: return LCHomeWidgetText.label("medium", "Medium")
        case .large: return LCHomeWidgetText.label("large", "Large")
        }
    }
    var symbol: String {
        switch self {
        case .small: return "square"
        case .medium: return "rectangle"
        case .large: return "square.grid.2x2"
        }
    }
}

private struct LCHomeWidgetDrawing {
    let face: LCHomeWidget.Face
    let now: Date
    let dark: Bool
    let ink = UIColor.label
    let accent = UIColor.systemOrange
    var calendar: Calendar { Calendar.autoupdatingCurrent }

    func draw(_ rect: CGRect, context c: CGContext) {
        let w = rect.width, h = rect.height
        guard min(w,h) > 0 else { return }
        let wide = w > 1.45 * h
        let paper = face.isCalendar ? UIColor.systemBackground :
            (face == .digital || face == .world ? UIColor(white: 0.085, alpha: 1) :
             UIColor(white: dark ? 0.19 : 0.83, alpha: 0.92))
        paper.setFill()
        c.fill(rect)
        let side = min(w,h)
        let left = wide ? CGRect(x: 0, y: 0, width: h, height: h) : rect
        let right = CGRect(x: h, y: 0, width: max(0, w - h), height: h)
        switch face {
        case .clock, .simple:
            dial(left, calendar: calendar, dark: false, numbers: face == .clock, context: c)
            if wide { digital(right, color: ink) }
        case .digital:
            digital(left, color: .white)
            if wide { dial(right, calendar: calendar, dark: true, numbers: false, context: c) }
        case .world:
            let cities = [("LIS", "Europe/Lisbon"), ("NYC", "America/New_York"),
                          ("TYO", "Asia/Tokyo"), ("SYD", "Australia/Sydney")]
            let columns = wide ? 4 : 2
            let cell = min(w / CGFloat(columns), h / (wide ? 1 : 2))
            for (i, city) in cities.enumerated() {
                var zone = calendar
                zone.timeZone = TimeZone(identifier: city.1) ?? .current
                let hour = zone.component(.hour, from: now)
                let box = CGRect(x: (CGFloat(i % columns) + 0.5) * w / CGFloat(columns) - cell / 2,
                                 y: (wide ? h / 2 - cell / 2 : h / 2 - cell + CGFloat(i / 2) * cell),
                                 width: cell, height: cell)
                dial(box, calendar: zone, dark: !(6..<18).contains(hour), numbers: false, city: city.0, context: c)
            }
        case .calendar, .date:
            if face == .date || wide { today(left, side: side) }
            if face == .calendar || wide { month(wide ? right : rect, context: c) }
        }
    }

    private func text(_ string: String, at center: CGPoint, size: CGFloat, width: CGFloat,
                      color: UIColor, weight: UIFont.Weight = .medium, mono: Bool = false) {
        let font = mono ? UIFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
                        : UIFont.systemFont(ofSize: size, weight: weight)
        var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let measure = (string as NSString).size(withAttributes: attributes)
        if measure.width > width {
            attributes[.font] = font.withSize(size * width / max(1, measure.width))
        }
        let bounds = (string as NSString).size(withAttributes: attributes)
        (string as NSString).draw(at: CGPoint(x: center.x - bounds.width / 2, y: center.y - bounds.height / 2),
                                  withAttributes: attributes)
    }

    private func dial(_ box: CGRect, calendar zone: Calendar, dark: Bool, numbers: Bool,
                      city: String? = nil, context c: CGContext) {
        let r = min(box.width, box.height) * 0.454
        let foreground: UIColor = dark ? .white : .black
        let background: UIColor = dark ? UIColor(white: 0.21, alpha: 1) : .white
        c.saveGState()
        defer { c.restoreGState() }
        c.translateBy(x: box.midX, y: box.midY)
        func circle(_ radius: CGFloat, _ color: UIColor) {
            color.setFill()
            c.fillEllipse(in: CGRect(x: -radius, y: -radius, width: 2 * radius, height: 2 * radius))
        }
        func point(_ angle: CGFloat, _ distance: CGFloat) -> CGPoint {
            CGPoint(x: sin(angle) * r * distance, y: -cos(angle) * r * distance)
        }
        func stroke(_ angle: CGFloat, _ from: CGFloat, _ to: CGFloat, _ width: CGFloat, _ color: UIColor) {
            c.setLineWidth(max(0.5, width * r))
            c.setStrokeColor(color.cgColor)
            c.move(to: point(angle, from))
            c.addLine(to: point(angle, to))
            c.strokePath()
        }
        circle(r, background)
        for i in 0..<60 where numbers || i % 5 == 0 {
            let angle = CGFloat(i) * .pi / 30
            let major = i % 5 == 0
            let length: CGFloat = numbers ? (major ? 0.88 : 0.93) : 0.73
            stroke(angle, length, 0.975, numbers ? (major ? 0.021 : 0.009) : 0.056,
                   foreground.withAlphaComponent(major && numbers ? 0.88 : 0.5))
            if numbers && major {
                text(String(i == 0 ? 12 : i / 5), at: point(angle, 0.715),
                     size: r * 0.218, width: r * 0.33, color: foreground)
            }
        }
        if let city {
            text(city, at: CGPoint(x: 0, y: -r * 0.4), size: r * 0.245, width: r,
                 color: foreground, weight: .semibold)
        }
        let time = zone.dateComponents([.hour, .minute, .second], from: now)
        let second = CGFloat(time.second ?? 0)
        let minute = CGFloat(time.minute ?? 0) + second / 60
        let hour = CGFloat((time.hour ?? 0) % 12) + minute / 60
        c.setLineCap(.round)
        stroke(hour * .pi / 6, -0.035, 0.49, 0.074, foreground)
        stroke(minute * .pi / 30, -0.035, 0.85, 0.049, foreground)
        circle(0.075 * r, foreground)
        stroke(second * .pi / 30, -0.21, 0.91, 0.018, accent)
        circle(0.046 * r, accent)
        circle(0.022 * r, background)
    }

    private func digital(_ box: CGRect, color: UIColor) {
        let side = min(box.width, box.height)
        let hour = now.formatted(date: .omitted, time: .shortened)
        text(hour, at: CGPoint(x: box.midX, y: box.midY - side * 0.05), size: side * 0.33,
             width: box.width * 0.89, color: color, weight: .semibold, mono: true)
        let date = now.formatted(.dateTime.weekday().day().month())
        text(date, at: CGPoint(x: box.midX, y: box.midY + side * 0.18), size: side * 0.105,
             width: box.width * 0.84, color: color.withAlphaComponent(0.82))
    }

    private func today(_ box: CGRect, side: CGFloat) {
        text(now.formatted(.dateTime.weekday(.wide)).uppercased(),
             at: CGPoint(x: box.midX, y: box.midY - side * 0.27),
             size: side * 0.105, width: box.width * 0.84, color: .systemRed, weight: .bold)
        text(now.formatted(.dateTime.day()), at: CGPoint(x: box.midX, y: box.midY + side * 0.06),
             size: side * 0.58, width: box.width * 0.86, color: ink, weight: .light)
    }

    private func month(_ box: CGRect, context c: CGContext) {
        let cal = calendar
        guard let start = cal.dateInterval(of: .month, for: now)?.start,
              let range = cal.range(of: .day, in: .month, for: now) else { return }
        let offset = (cal.component(.weekday, from: start) + 7 - cal.firstWeekday) % 7
        let today = cal.component(.day, from: now)
        let side = min(box.width, box.height)
        let dx = side * 0.126, dy = side * 0.108
        text(now.formatted(.dateTime.month(.wide)).uppercased(), at: CGPoint(x: box.midX, y: box.midY - side * 0.382),
             size: side * 0.087, width: side * 0.83, color: .systemRed, weight: .bold)
        let symbols = cal.veryShortStandaloneWeekdaySymbols
        for i in 0..<7 {
            let p = CGPoint(x: box.midX + CGFloat(i - 3) * dx, y: box.midY - side * 0.266)
            text(symbols[(i + cal.firstWeekday - 1) % 7], at: p, size: side * 0.063, width: dx,
                 color: .secondaryLabel, weight: .bold)
        }
        for day in range {
            let index = offset + day - 1
            let p = CGPoint(x: box.midX + CGFloat(index % 7 - 3) * dx,
                            y: box.midY - side * 0.153 + CGFloat(index / 7) * dy)
            if day == today {
                UIColor.systemRed.setFill()
                c.fillEllipse(in: CGRect(x: p.x - dy / 2, y: p.y - dy / 2, width: dy, height: dy))
            }
            text(String(day), at: p, size: side * 0.074, width: dx * 0.95,
                 color: day == today ? .white : ink, weight: .semibold, mono: true)
        }
    }
}

// One timer per visible face. Redrawing a second hand never invalidates
// the SwiftUI grid, its selection, the wallpaper or the app catalogue.
final class LCHomeWidgetControl: LCHomeDragControl {
    var face: LCHomeWidget.Face = .clock
    var tap: (() -> Void)?
    private var timer: Timer?
    private var running = false
    private var lastBounds: CGRect = .null

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        clipsToBounds = true
        layer.cornerCurve = .continuous
        contentMode = .redraw
        isAccessibilityElement = true
        accessibilityTraits = .button
        addTarget(self, action: #selector(open), for: .touchUpInside)
        NotificationCenter.default.addObserver(self, selector: #selector(refresh),
                                                name: UIApplication.significantTimeChangeNotification, object: nil)
    }
    required init?(coder: NSCoder) { nil }
    deinit { timer?.invalidate() }

    @objc private func open() {
        guard site?.owner.isDragging != true else { return }
        tap?()
    }
    override func accessibilityActivate() -> Bool { open(); return true }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard lastBounds != bounds else { return }
        lastBounds = bounds
        layer.cornerRadius = min(bounds.width, bounds.height) * 0.168
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        schedule()
    }

    func update(_ next: LCHomeWidget.Face, live: Bool) {
        guard next != face || running != live || accessibilityLabel == nil else { return }
        face = next
        running = live
        accessibilityLabel = next.title
        schedule()
    }

    private func schedule() {
        timer?.invalidate()
        timer = nil
        refresh()
        guard running, window != nil else { return }
        let interval: TimeInterval = face.isCalendar || face == .digital ? 60 : 1
        let next = (floor(Date.timeIntervalSinceReferenceDate / interval) + 1) * interval + 0.01
        let timer = Timer(fire: Date(timeIntervalSinceReferenceDate: next), interval: interval,
                          repeats: true) { [weak self] _ in self?.refresh() }
        timer.tolerance = interval == 1 ? 0.045 : 0.3
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    @objc private func refresh() {
        let now = Date()
        accessibilityValue = face.isCalendar ? now.formatted(date: .complete, time: .omitted)
                                             : now.formatted(date: .omitted, time: .shortened)
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let c = UIGraphicsGetCurrentContext() else { return }
        LCHomeWidgetDrawing(face: face, now: Date(), dark: traitCollection.userInterfaceStyle == .dark)
            .draw(bounds, context: c)
    }
}

struct LCHomeWidgetArt: UIViewRepresentable {
    let face: LCHomeWidget.Face
    var site: LCHomeDragSite?
    var live = true
    var identifier = ""
    var menu: (() -> UIMenu?)?
    var tap: (() -> Void)?
    @Environment(\.scenePhase) private var phase

    func makeUIView(context: Context) -> LCHomeWidgetControl { LCHomeWidgetControl(frame: .zero) }
    func updateUIView(_ control: LCHomeWidgetControl, context: Context) {
        control.site = site
        control.actions = menu
        control.tap = tap
        control.accessibilityIdentifier = identifier
        control.update(face, live: live && phase == .active)
    }
}
