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
    static let city = label("city", "City")
    static let cityTime = label("cityTime", "Add a city to check the time at that location.")
    static let calendar = label("calendar", "Calendar")
    static let time = label("time", "Display the current time.")
    static let zones = label("zones", "See the time in four cities around the world.")
    static let today = label("today", "See today’s date at a glance.")
    static let month = label("month", "View the current month with today highlighted.")
    static let top = label("top", "Top Hit")
    static let apps = label("apps", "Apps")
    static let inApps = label("inApps", "Search in Apps")
    static let store = label("store", "Search App Store")
    static let maps = label("maps", "Search Maps")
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
        case .square: return provider + " III"
        case .digital: return LCHomeWidgetText.label("digital", "Clock Digital")
        case .city: return LCHomeWidgetText.city + " I"
        case .citySimple: return LCHomeWidgetText.city + " II"
        case .citySquare: return LCHomeWidgetText.city + " III"
        case .cityDigital: return LCHomeWidgetText.label("cityDigital", "City Digital")
        case .world: return LCHomeWidgetText.label("world", "World Clock")
        case .calendar: return LCHomeWidgetText.label("monthTitle", "Month")
        case .date: return LCHomeWidgetText.label("date", "Today")
        }
    }
    var detail: String {
        switch self {
        case .world: return LCHomeWidgetText.zones
        case .city, .citySimple, .citySquare, .cityDigital: return LCHomeWidgetText.cityTime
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
        case .large: return "square.split.2x1"
        }
    }
}

private struct LCHomeClockDial {
    let center: CGPoint
    let radius: CGFloat
    let time: LCHomeClockPhase
    let foreground: UIColor
    let background: UIColor
}

private struct LCHomeWidgetDrawing {
    let face: LCHomeWidget.Face
    let now: Date
    let dark: Bool
    var city: String? = nil
    let ink = UIColor.label
    let accent = UIColor(red: 1, green: 0.53, blue: 0, alpha: 1)
    var animateDial: ((LCHomeClockDial) -> Void)? = nil
    var calendar: Calendar { Calendar.autoupdatingCurrent }

    func draw(_ rect: CGRect, context c: CGContext) {
        let w = rect.width, h = rect.height
        guard min(w,h) > 0 else { return }
        let wide = w > 1.45 * h
        let calendarPaper = dark ? UIColor(red: 0.110, green: 0.110, blue: 0.118, alpha: 1) : .white
        let paper = face.isCalendar ? calendarPaper :
            (face == .digital || face == .world ? UIColor(white: 0.085, alpha: 1) :
             UIColor(white: dark ? 0.25 : 0.64, alpha: 0.85))
        paper.setFill()
        c.fill(rect)
        let side = min(w,h)
        let left = wide ? CGRect(x: 0, y: 0, width: h, height: h) : rect
        let right = CGRect(x: h, y: 0, width: max(0, w - h), height: h)
        switch face {
        case .clock, .simple, .square:
            dial(left, calendar: calendar, dark: false, numbers: face != .simple, square: face == .square, context: c)
            if wide { digital(right, color: ink) }
        case .city, .citySimple, .citySquare, .cityDigital:
            let identifier = city ?? LCHomeWidget.defaultCity
            let name = LCHomeWidget.cityName(identifier)
            var zone = calendar
            zone.timeZone = TimeZone(identifier: identifier) ?? .current
            let night = !(6..<18).contains(zone.component(.hour, from: now))
            let code = String(name.uppercased().prefix(3))
            if face == .cityDigital {
                digitalDial(left, zone: zone, dark: night, city: code, context: c)
            } else {
                dial(left, calendar: zone, dark: night, numbers: face != .citySimple, city: code,
                     square: face == .citySquare, context: c)
            }
            if wide {
                text(name, at: CGPoint(x: right.midX, y: right.midY), size: side * 0.15,
                     width: right.width * 0.86, color: ink, weight: .semibold)
            }
        case .digital:
            digitalDial(left, zone: calendar, dark: false, city: nil, context: c)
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
                      city: String? = nil, square: Bool = false, context c: CGContext) {
        let r = min(box.width, box.height) * (square ? 0.5 : 0.448)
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
        if square {
            background.setFill()
            UIBezierPath(roundedRect: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r),
                         cornerRadius: 0.336 * r).fill()
        } else {
            circle(r, background)
        }
        for i in 0..<60 where numbers || i % 5 == 0 {
            let angle = CGFloat(i) * .pi / 30
            let major = i % 5 == 0
            let edge: CGFloat = square ? min(1.235, 0.958 / max(abs(sin(angle)), abs(cos(angle)))) : 0.965
            let length: CGFloat = square ? (major ? 0.205 : 0.09) : (numbers ? (major ? 0.063 : 0.033) : 0.235)
            stroke(angle, edge - length, edge, numbers ? (major ? 0.023 : 0.012) : 0.056,
                   foreground.withAlphaComponent(major && numbers ? 0.88 : 0.5))
            if numbers && major && (!square || i % 15 == 0) {
                text(String(i == 0 ? 12 : i / 5), at: point(angle, square ? 0.60 : 0.731),
                     size: r * 0.228, width: r * 0.34, color: foreground, weight: .medium)
            }
        }
        if let city {
            text(city, at: CGPoint(x: 0, y: -r * 0.4), size: r * 0.245, width: r,
                 color: foreground, weight: .semibold)
        }
        let time = LCHomeClockPhase(now, calendar: zone)
        if let animateDial {
            animateDial(LCHomeClockDial(center: CGPoint(x: box.midX, y: box.midY), radius: r,
                                        time: time, foreground: foreground, background: background))
            return
        }
        c.setLineCap(.round)
        stroke(time.hour * .pi / 6, -0.035, 0.54, 0.067, foreground)
        stroke(time.minute * .pi / 30, -0.035, 0.89, 0.056, foreground)
        circle(0.062 * r, foreground)
        stroke(time.second * .pi / 30, -0.17, 0.94, 0.016, accent)
        circle(0.043 * r, accent)
        circle(0.019 * r, background)
    }

    private func digitalDial(_ box: CGRect, zone: Calendar, dark: Bool, city: String?, context c: CGContext) {
        let side = min(box.width, box.height)
        let ink: UIColor = dark ? .white : .black
        let paper: UIColor = dark ? .black : UIColor(white: 0.96, alpha: 1)
        paper.setFill()
        UIBezierPath(roundedRect: box, cornerRadius: 0.168 * side).fill()
        c.saveGState()
        defer { c.restoreGState() }
        c.translateBy(x: box.midX, y: box.midY)
        c.setStrokeColor(ink.withAlphaComponent(0.56).cgColor)
        for i in 0..<60 {
            let angle = CGFloat(i) * .pi / 30
            let dx = sin(angle), dy = -cos(angle)
            let radius = side * min(0.61, 0.46 / max(abs(dx), abs(dy)))
            let start = radius - side * (i % 5 == 0 ? 0.064 : 0.027)
            c.setLineWidth(side * (i % 5 == 0 ? 0.018 : 0.009))
            c.move(to: CGPoint(x: start * dx, y: start * dy))
            c.addLine(to: CGPoint(x: radius * dx, y: radius * dy))
            c.strokePath()
        }
        let format = DateFormatter()
        format.locale = .autoupdatingCurrent
        format.timeZone = zone.timeZone
        let hour = zone.component(.hour, from: now) % 12
        if DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current)?.contains("a") == true {
            format.dateFormat = "h:mm"
        } else {
            format.dateFormat = "H:mm"
        }
        let value = format.string(from: now) as NSString
        let font = UIFont.monospacedDigitSystemFont(ofSize: side * 0.54, weight: .bold)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink]
        let measure = value.size(withAttributes: attrs)
        c.saveGState()
        c.scaleBy(x: side * (hour == 10 || hour == 11 || hour == 0 ? 0.72 : 0.67) / max(1, measure.width), y: 1)
        value.draw(at: CGPoint(x: -measure.width / 2, y: -measure.height / 2), withAttributes: attrs)
        c.restoreGState()
        if let city {
            text(city, at: CGPoint(x: 0, y: -side * 0.293), size: side * 0.09, width: side * 0.46,
                 color: ink, weight: .semibold)
            let offset = zone.timeZone.secondsFromGMT(for: now) - TimeZone.current.secondsFromGMT(for: now)
            let suffix = abs(offset) % 3600 == 0 ? "" : String(format: ":%02d", abs(offset) / 60 % 60)
            let difference = (offset >= 0 ? "+" : "−") + String(abs(offset) / 3600) + suffix
            text(difference, at: CGPoint(x: 0, y: side * 0.298), size: side * 0.084,
                 width: side * 0.44, color: ink, weight: .semibold)
        }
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
        let weeks = (offset + range.count + 6) / 7
        let dx = side * 0.126, dy = side * (weeks > 5 ? 0.103 : 0.119)
        let red = dark ? UIColor(red: 1, green: 0.271, blue: 0.227, alpha: 1) : UIColor.systemRed
        let muted = dark ? UIColor(red: 0.60, green: 0.60, blue: 0.625, alpha: 1) : UIColor.secondaryLabel
        let label = now.formatted(.dateTime.month(.wide)).localizedUppercase as NSString
        let font = UIFont.systemFont(ofSize: side * 0.077, weight: .semibold)
        let measured = label.size(withAttributes: [.font: font])
        let w = min(side * 0.815, measured.width)
        text(label as String, at: CGPoint(x: box.midX - side * 0.405 + w / 2, y: box.midY - side * 0.359),
             size: font.pointSize, width: w, color: red, weight: .semibold)
        let short = cal.shortStandaloneWeekdaySymbols
        let initials = cal.veryShortStandaloneWeekdaySymbols
        for i in 0..<7 {
            let index = (i + cal.firstWeekday - 1) % 7
            let initial = initials[index]
            let name = initials.filter { $0 == initial }.count > 1 ? String(short[index].prefix(2)) : initial
            let p = CGPoint(x: box.midX + CGFloat(i - 3) * dx, y: box.midY - side * 0.240)
            let weekend = cal.date(byAdding: .day, value: i - offset, to: start).map { cal.isDateInWeekend($0) } ?? false
            text(name, at: p, size: side * 0.06, width: dx,
                 color: weekend ? muted : ink, weight: .medium)
        }
        for day in range {
            let index = offset + day - 1
            let p = CGPoint(x: box.midX + CGFloat(index % 7 - 3) * dx,
                            y: box.midY - side * (weeks > 5 ? 0.126 : 0.114) + CGFloat(index / 7) * dy)
            if day == today {
                red.setFill()
                let d = min(dy, side * 0.105)
                c.fillEllipse(in: CGRect(x: p.x - d / 2, y: p.y - d / 2, width: d, height: d))
            }
            let weekend = cal.date(byAdding: .day, value: day - 1, to: start).map { cal.isDateInWeekend($0) } ?? false
            text(String(day), at: p, size: side * 0.065, width: dx * 0.94,
                 color: day == today ? .white : (weekend ? muted : ink), weight: .medium, mono: true)
        }
    }
}

// RenderServer rotates the hands. The minute timer only updates the
// accessibility value, dates, digital clock and day/night colours.
final class LCHomeWidgetControl: LCHomeDragControl {
    var face: LCHomeWidget.Face = .clock
    private var city: String?
    var tap: (() -> Void)?
    private var timer: Timer?
    private var running = false
    private var hands: [CALayer] = []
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
        for name in [UIApplication.significantTimeChangeNotification,
                     UIApplication.didBecomeActiveNotification, UIAccessibility.reduceMotionStatusDidChangeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(schedule), name: name, object: nil)
        }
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

    func update(_ next: LCHomeWidget.Face, city: String?, live: Bool) {
        guard next != face || self.city != city || running != live || accessibilityLabel == nil else { return }
        face = next
        self.city = city
        running = live
        accessibilityLabel = next.title + (city.map { ", " + LCHomeWidget.cityName($0) } ?? "")
        schedule()
    }

    private var sweeps: Bool {
        running && window != nil && !face.isCalendar && !UIAccessibility.isReduceMotionEnabled
    }

    private func clearHands() {
        for hand in hands { hand.removeFromSuperlayer() }
        hands.removeAll(keepingCapacity: true)
    }

    @objc private func schedule() {
        timer?.invalidate()
        timer = nil
        clearHands()
        refresh()
        guard running, window != nil else { return }
        let interval: TimeInterval = face.isCalendar || sweeps || face == .cityDigital || (face == .digital && bounds.width <= 1.45 * bounds.height) ? 60 : 1
        let next = (floor(Date.timeIntervalSinceReferenceDate / interval) + 1) * interval + 0.01
        let timer = Timer(fire: Date(timeIntervalSinceReferenceDate: next), interval: interval,
                          repeats: true) { [weak self] _ in self?.refresh() }
        timer.tolerance = interval == 1 ? 0.045 : 0.3
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    @objc private func refresh() {
        let now = Date()
        if let city, let zone = TimeZone(identifier: city) {
            let format = DateFormatter()
            format.timeZone = zone
            format.timeStyle = .short
            accessibilityValue = format.string(from: now)
        } else {
            accessibilityValue = face.isCalendar ? now.formatted(date: .complete, time: .omitted)
                                                 : now.formatted(date: .omitted, time: .shortened)
        }
        // A wide analogue widget includes a digital clock and a date.
        // Leave the animation running on pure dials, refresh the text on wide faces.
        if (face == .clock || face == .simple || face == .square) && bounds.width <= 1.45 * bounds.height &&
            sweeps && !hands.isEmpty { return }
        setNeedsDisplay()
    }

    private func install(_ dial: LCHomeClockDial, accent: UIColor, sampled: CFTimeInterval) {
        let r = dial.radius
        func hand(_ angle: CGFloat, _ from: CGFloat, _ to: CGFloat, _ width: CGFloat,
                  _ color: UIColor, _ period: CFTimeInterval) {
            let line = CAShapeLayer()
            line.bounds = CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r)
            line.position = dial.center
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 0, y: -from * r))
            path.addLine(to: CGPoint(x: 0, y: -to * r))
            line.path = path
            line.strokeColor = color.cgColor
            line.lineWidth = max(0.5, width * r)
            line.lineCap = .round
            line.contentsScale = traitCollection.displayScale
            line.transform = CATransform3DMakeRotation(angle, 0, 0, 1)
            layer.addSublayer(line)
            hands.append(line)
            let sweep = CABasicAnimation(keyPath: "transform.rotation.z")
            sweep.fromValue = angle
            sweep.toValue = angle + 2 * CGFloat.pi
            sweep.duration = period
            sweep.beginTime = line.convertTime(sampled, from: nil)
            sweep.timingFunction = CAMediaTimingFunction(name: .linear)
            sweep.repeatCount = .infinity
            if period == 60, LCHomeMotion.peak(in: window) > 60 {
                sweep.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 120, preferred: 60)
            }
            line.add(sweep, forKey: "sweep")
        }
        func pin(_ fraction: CGFloat, _ color: UIColor) {
            let dot = CALayer()
            dot.position = dial.center
            let radius = r * fraction
            dot.bounds = CGRect(x: 0, y: 0, width: 2 * radius, height: 2 * radius)
            dot.cornerRadius = radius
            dot.backgroundColor = color.cgColor
            layer.addSublayer(dot)
            hands.append(dot)
        }
        hand(dial.time.hour * .pi / 6, -0.035, 0.54, 0.067, dial.foreground, 43200)
        hand(dial.time.minute * .pi / 30, -0.035, 0.89, 0.056, dial.foreground, 3600)
        pin(0.062, dial.foreground)
        hand(dial.time.second * .pi / 30, -0.17, 0.94, 0.016, accent, 60)
        pin(0.043, accent)
        pin(0.019, dial.background)
    }

    override func draw(_ rect: CGRect) {
        guard let c = UIGraphicsGetCurrentContext() else { return }
        let sampled = CACurrentMediaTime()
        var drawing = LCHomeWidgetDrawing(face: face, now: Date(), dark: traitCollection.userInterfaceStyle == .dark, city: city)
        var dials = [LCHomeClockDial]()
        if sweeps { drawing.animateDial = { dials.append($0) } }
        drawing.draw(bounds, context: c)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clearHands()
        for dial in dials { install(dial, accent: drawing.accent, sampled: sampled) }
        CATransaction.commit()
    }

    override func artwork() -> UIImage {
        // CALayer.render would copy the initial model angles, potentially
        // making the second hand jump backwards when the user lifts a clock.
        let drawing = LCHomeWidgetDrawing(face: face, now: Date(), dark: traitCollection.userInterfaceStyle == .dark, city: city)
        return UIGraphicsImageRenderer(bounds: bounds).image { drawing.draw(bounds, context: $0.cgContext) }
    }
}

struct LCHomeWidgetArt: UIViewRepresentable {
    let face: LCHomeWidget.Face
    var city: String? = nil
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
        control.update(face, city: city, live: live && phase == .active)
    }
}
