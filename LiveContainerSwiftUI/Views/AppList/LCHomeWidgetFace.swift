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
    static let separate = label("separate", "Move Out of Stack")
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
    var animateTicks: ((CGRect, CGFloat, UIColor) -> Void)? = nil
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
        let paper: UIColor = dark ? .black : .white
        paper.setFill()
        if box.width == box.height && box.minX == 0 && city == nil {
            c.fill(box)
        } else {
            UIBezierPath(roundedRect: box, cornerRadius: LCHomeWidget.corner * side).fill()
        }
        c.saveGState()
        defer { c.restoreGState() }
        c.translateBy(x: box.midX, y: box.midY)
        let phase = LCHomeClockPhase(now, calendar: zone)
        if let animateTicks {
            animateTicks(box, phase.second, ink)
        } else {
            c.setLineCap(.round)
            c.setLineWidth(side * 0.011)
            for i in 0..<60 {
                let age = (phase.second + 60 - CGFloat(i)).truncatingRemainder(dividingBy: 60)
                c.setStrokeColor(ink.withAlphaComponent(1 - age * 0.91 / 60).cgColor)
                c.addPath(LCHomeDigital.tick(i, side: side))
                c.strokePath()
            }
        }
        let usesPeriod = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current)?.contains("a") == true
        let hour = zone.component(.hour, from: now)
        let display = usesPeriod ? (hour + 11) % 12 + 1 : hour
        let value = String(format: "%d:%02d", display, zone.component(.minute, from: now))
        LCHomeDigital.draw(value, side: side, ink: ink, in: c)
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
        let dx = side * 0.1245, dy = side * (weeks > 5 ? 0.103 : 0.1195)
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
            let p = CGPoint(x: box.midX + CGFloat(i - 3) * dx, y: box.midY - side * 0.238)
            let weekend = cal.date(byAdding: .day, value: i - offset, to: start).map { cal.isDateInWeekend($0) } ?? false
            text(name, at: p, size: side * 0.06, width: dx,
                 color: weekend ? muted : ink, weight: .medium)
        }
        for day in range {
            let index = offset + day - 1
            let p = CGPoint(x: box.midX + CGFloat(index % 7 - 3) * dx,
                            y: box.midY - side * (weeks > 5 ? 0.126 : 0.113) + CGFloat(index / 7) * dy)
            if day == today {
                red.setFill()
                let d = min(dy, side * 0.105)
                c.fillEllipse(in: CGRect(x: p.x - d / 2, y: p.y - d / 2, width: d, height: d))
            }
            let weekend = cal.date(byAdding: .day, value: day - 1, to: start).map { cal.isDateInWeekend($0) } ?? false
            text(String(day), at: p, size: side * 0.063, width: dx * 0.94,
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
    var turn: ((Int) -> Void)? {
        didSet {
            for swipe in swipes { swipe.isEnabled = turn != nil }
            if turn != nil { accessibilityTraits.insert(.adjustable) }
            else { accessibilityTraits.remove(.adjustable) }
        }
    }
    private var swipes: [UISwipeGestureRecognizer] = []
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
        for direction in [UISwipeGestureRecognizer.Direction.up, .down] {
            let swipe = UISwipeGestureRecognizer(target: self, action: #selector(swipeCard(_:)))
            swipe.direction = direction
            swipe.isEnabled = false
            addGestureRecognizer(swipe)
            swipes.append(swipe)
        }
        for name in [UIApplication.significantTimeChangeNotification,
                     UIApplication.didBecomeActiveNotification, UIAccessibility.reduceMotionStatusDidChangeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(schedule), name: name, object: nil)
        }
    }
    required init?(coder: NSCoder) { nil }
    deinit { timer?.invalidate() }

    @objc private func swipeCard(_ swipe: UISwipeGestureRecognizer) {
        turnCard(swipe.direction == .up ? 1 : -1)
    }
    override func accessibilityIncrement() { turnCard(1) }
    override func accessibilityDecrement() { turnCard(-1) }

    private func turnCard(_ step: Int) {
        guard let turn, site?.owner.isDragging != true else { return }
        let transition = CATransition()
        transition.type = UIAccessibility.isReduceMotionEnabled ? .fade : .push
        transition.subtype = step > 0 ? .fromTop : .fromBottom
        transition.duration = UIAccessibility.isReduceMotionEnabled ? 0.12 : 0.32
        transition.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.75, 0.3, 1)
        layer.add(transition, forKey: "card")
        turn(step)
    }

    @objc private func open() {
        guard site?.owner.isDragging != true else { return }
        tap?()
    }
    override func accessibilityActivate() -> Bool { open(); return true }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard lastBounds != bounds else { return }
        lastBounds = bounds
        layer.cornerRadius = min(bounds.width, bounds.height) * LCHomeWidget.corner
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
        let interval: TimeInterval = face.isCalendar || sweeps ? 60 : 1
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

    private func installTicks(_ rect: CGRect, second: CGFloat, ink: UIColor, sampled: CFTimeInterval) {
        let side = min(rect.width, rect.height)
        let path = CGMutablePath()
        for i in 0..<60 { path.addPath(LCHomeDigital.tick(i, side: side)) }
        let mask = CAShapeLayer()
        mask.bounds = CGRect(x: -side / 2, y: -side / 2, width: side, height: side)
        mask.position = CGPoint(x: rect.width / 2, y: rect.height / 2)
        mask.path = path
        mask.strokeColor = UIColor.black.cgColor
        mask.fillColor = nil
        mask.lineWidth = 0.011 * side
        mask.lineCap = .round
        mask.contentsScale = traitCollection.displayScale

        let rim = CALayer()
        rim.frame = rect
        rim.mask = mask
        let sweep = CAGradientLayer()
        sweep.type = .conic
        sweep.startPoint = CGPoint(x: 0.5, y: 0.5)
        sweep.endPoint = CGPoint(x: 0.5, y: 0)
        sweep.colors = [ink.withAlphaComponent(0.09).cgColor, ink.cgColor, ink.cgColor]
        sweep.locations = [0, 0.94, 1]
        // Only the gradient turns. The mask and the numerals stay still.
        sweep.bounds = CGRect(x: 0, y: 0, width: 1.5 * side, height: 1.5 * side)
        sweep.position = mask.position
        let angle = second * .pi / 30
        sweep.transform = CATransform3DMakeRotation(angle, 0, 0, 1)
        rim.addSublayer(sweep)
        layer.addSublayer(rim)
        hands.append(rim)
        let revolution = CABasicAnimation(keyPath: "transform.rotation.z")
        revolution.fromValue = angle
        revolution.toValue = angle + 2 * CGFloat.pi
        revolution.duration = 60
        revolution.beginTime = sweep.convertTime(sampled, from: nil)
        revolution.timingFunction = CAMediaTimingFunction(name: .linear)
        revolution.repeatCount = .infinity
        sweep.add(revolution, forKey: "seconds")
    }

    override func draw(_ rect: CGRect) {
        guard let c = UIGraphicsGetCurrentContext() else { return }
        let sampled = CACurrentMediaTime()
        var drawing = LCHomeWidgetDrawing(face: face, now: Date(), dark: traitCollection.userInterfaceStyle == .dark, city: city)
        var dials = [LCHomeClockDial]()
        var ring: (CGRect, CGFloat, UIColor)?
        if sweeps {
            drawing.animateDial = { dials.append($0) }
            drawing.animateTicks = { ring = ($0, $1, $2) }
        }
        drawing.draw(bounds, context: c)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clearHands()
        for dial in dials { install(dial, accent: drawing.accent, sampled: sampled) }
        if let ring { installTicks(ring.0, second: ring.1, ink: ring.2, sampled: sampled) }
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
    var turn: ((Int) -> Void)? = nil
    @Environment(\.scenePhase) private var phase

    func makeUIView(context: Context) -> LCHomeWidgetControl { LCHomeWidgetControl(frame: .zero) }
    func updateUIView(_ control: LCHomeWidgetControl, context: Context) {
        control.site = site
        control.actions = menu
        control.tap = tap
        control.turn = turn
        control.accessibilityIdentifier = identifier
        control.update(face, city: city, live: live && phase == .active)
    }
}

// Geometry in a 510-unit artboard. The colon has its own circular counters.
// Only unusually wide four-digit times need horizontal fitting.
private enum LCHomeDigital {
    static func tick(_ index: Int, side: CGFloat) -> CGPath {
        let a = CGFloat(index) * .pi / 30
        let dx = sin(a), dy = -cos(a)
        let r = min(0.58, 0.438 / max(abs(dx), abs(dy)))
        let line = CGMutablePath()
        line.move(to: CGPoint(x: side * (r - 0.014) * dx, y: side * (r - 0.014) * dy))
        line.addLine(to: CGPoint(x: side * (r + 0.014) * dx, y: side * (r + 0.014) * dy))
        return line
    }

    static func draw(_ string: String, side: CGFloat, ink: UIColor, in c: CGContext) {
        let digits = Array(string)
        func width(_ digit: Character) -> CGFloat {
            switch digit {
            case ":": return 34
            case "1": return 57
            case "7": return 81
            default: return 88
            }
        }
        let total = digits.reduce(CGFloat.zero) { $0 + width($1) } + 13 * CGFloat(digits.count - 1)
        let scale = side / 510
        c.saveGState()
        defer { c.restoreGState() }
        c.scaleBy(x: scale * min(1, 396 / total), y: scale)
        c.translateBy(x: -total / 2, y: -100)
        c.setFillColor(ink.cgColor)
        c.setStrokeColor(ink.cgColor)
        c.setLineWidth(27)
        c.setLineJoin(.round)
        c.setLineCap(.butt)
        for digit in digits {
            drawDigit(digit, in: c)
            c.translateBy(x: width(digit) + 13, y: 0)
        }
    }

    private static func drawDigit(_ digit: Character, in c: CGContext) {
        func block(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
            let rect = CGRect(x: x, y: y, width: w, height: h)
            c.addPath(CGPath(roundedRect: rect, cornerWidth: 5, cornerHeight: 5, transform: nil))
            c.fillPath()
        }
        func loop(_ y: CGFloat, _ height: CGFloat) {
            let rect = CGRect(x: 14, y: y + 14, width: 60, height: height - 28)
            c.addPath(CGPath(roundedRect: rect, cornerWidth: 30, cornerHeight: 30, transform: nil))
            c.strokePath()
        }
        func start(_ x: CGFloat, _ y: CGFloat) { c.move(to: CGPoint(x: x, y: y)) }
        func line(_ x: CGFloat, _ y: CGFloat) { c.addLine(to: CGPoint(x: x, y: y)) }
        func bend(_ x: CGFloat, _ y: CGFloat, _ a: CGFloat, _ b: CGFloat, _ d: CGFloat, _ e: CGFloat) {
            c.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: a, y: b), control2: CGPoint(x: d, y: e))
        }
        func crown() {
            start(15, 57)
            line(15, 43)
            bend(72, 43, 15, 5, 72, 5)
        }
        func lower() {
            line(74, 153)
            bend(14, 153, 74, 193, 14, 193)
            line(14, 139)
        }
        switch digit {
        case ":":
            for y in [CGFloat(31), 132] { c.fillEllipse(in: CGRect(x: 0, y: y, width: 34, height: 34)) }
        case "0":
            loop(0, 198)
        case "1":
            block(28, 2, 29, 194)
            start(0, 27)
            bend(33, 2, 0, 23, 26, 2)
            line(36, 27)
            line(7, 49)
            bend(0, 46, 3, 52, 0, 51)
            c.fillPath()
        case "2":
            crown()
            line(72, 58)
            bend(14, 162, 72, 91, 14, 120)
            line(14, 183)
            c.strokePath()
            block(0.5, 169, 86, 27)
            block(1.5, 42, 27, 17)
        case "3":
            crown()
            line(72, 65)
            bend(42, 96, 72, 86, 61, 96)
            line(33, 96)
            line(42, 96)
            bend(74, 129, 63, 96, 74, 107)
            lower()
            c.strokePath()
            block(29, 84, 23, 24)
            block(1.5, 42, 27, 19)
            block(0.5, 135, 27, 20)
        case "4":
            start(63, 19)
            line(14, 119)
            line(14, 136)
            line(87, 136)
            c.strokePath()
            block(49, 2, 27, 194)
            block(61, 123, 27, 26)
        case "5":
            block(2, 2, 80, 26)
            start(16, 15)
            line(15, 91)
            bend(74, 112, 38, 67, 74, 76)
            lower()
            c.strokePath()
            block(0.5, 134, 27, 20)
        case "6", "9":
            c.saveGState()
            if digit == "9" { c.translateBy(x: 88, y: 198); c.scaleBy(x: -1, y: -1) }
            loop(80, 118)
            start(14, 125)
            line(14, 45)
            bend(73, 45, 14, 4, 73, 4)
            line(73, 58)
            c.strokePath()
            block(59.5, 42, 27, 19)
            c.restoreGState()
        case "7":
            block(0, 2, 81, 26)
            start(67, 16)
            line(67, 28)
            line(24, 192)
            c.strokePath()
            start(10, 190)
            line(38, 190)
            bend(32, 196, 37, 195, 36, 196)
            line(15, 196)
            bend(10, 190, 11, 196, 9, 195)
            c.fillPath()
        default:
            loop(0, 110)
            loop(84, 114)
        }
    }
}
