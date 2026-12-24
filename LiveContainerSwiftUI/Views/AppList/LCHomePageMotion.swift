// Geometry and gesture thresholds are shared by the device and standalone tests.
import Foundation

// Ignore hesitant taps, diagonal page flicks and a pull reversed before lift.
enum LCHomePull {
    static func opens(_ travel: CGSize, predicted: CGSize) -> Bool {
        guard travel.height.isFinite, travel.width.isFinite, predicted.height.isFinite,
              travel.height > 22, travel.height > 1.5 * abs(travel.width),
              predicted.height >= travel.height - 18 else { return false }
        return travel.height >= 48 || predicted.height >= 92
    }
}

enum LCHomeLaunchMotion {
    static let open = 0.36
    static let close = 0.29

    static func origin(icon: CGRect, target: CGRect) -> (x: CGFloat, y: CGFloat, sx: CGFloat, sy: CGFloat) {
        guard !target.isEmpty, !icon.isEmpty else { return (0, 0, 1, 1) }
        return (icon.midX - target.midX, icon.midY - target.midY,
                icon.width / target.width, icon.height / target.height)
    }
}

enum LCHomeLauncherStyle: String, CaseIterable {
    case classic = "ios18"
    case glass = "ios26"
    var title: String { self == .glass ? "iOS 26/27" : "iOS 18" }
}

// All distances are in screen points, never relative to the moving capsule.
// Reversing at an end stop should turn the first page with a short drag even
// if most of the previous movement was beyond the end of the library.
struct LCHomeScrub {
    let count: Int
    let rtl: Bool
    private(set) var page: Int
    private(set) var moved = false
    private(set) var rejected = false
    private var anchor: CGFloat = 0

    init(start: Int, count: Int, rtl: Bool) {
        self.count = max(count, 1)
        self.rtl = rtl
        page = min(max(start, 0), max(count - 1, 0))
    }

    mutating func update(x: CGFloat, y: CGFloat) {
        guard !rejected, x.isFinite, y.isFinite else { return }
        if !moved {
            if abs(y) > 10 && abs(y) > abs(x) { rejected = true; return }
            guard abs(x) >= 5 else { return }
            moved = true
        }
        let displacement = rtl ? -x : x
        // The small dead band between forward and reverse crossings keeps
        // both the selected page and feedback stable under a stationary finger.
        let stride = max(CGFloat(11), 18 - CGFloat(max(0, count - 5)))
        let step = stride * 0.58
        while page < count - 1 && displacement - anchor >= step {
            page += 1
            anchor += stride
        }
        while page > 0 && displacement - anchor <= -step {
            page -= 1
            anchor -= stride
        }
        if page == 0 { anchor = min(anchor, displacement) }
        if page == count - 1 { anchor = max(anchor, displacement) }
    }

    // The timer is only a visual cue. Classify the gesture from UIKit's
    // input timestamps, even when a frame is late or input was coalesced.
    func isSearchTap(inside: Bool, duration: TimeInterval) -> Bool {
        inside && !moved && !rejected && duration >= 0 && (count == 1 || duration < 0.42)
    }

    static func offset(_ x: CGFloat) -> CGFloat {
        guard x.isFinite else { return 0 }
        return 17 * tanh(x / 32)
    }

    static func scale(dot: Int, current: Int) -> CGFloat {
        switch abs(dot - current) {
        case 0...2: return 1
        case 3: return 0.64
        default: return 0.44
        }
    }

    static func preview(start: Int, count: Int, fraction: CGFloat, rtl: Bool) -> Int {
        let shift = abs(fraction) >= 0.5 ? (fraction < 0 ? 1 : -1) : 0
        return min(max(0, count - 1), max(0, start + (rtl ? -shift : shift)))
    }
}

// The coordinate system here is pages, increasing with the reading order.
// A gesture can interrupt the previous animation between two whole pages.
struct LCHomePan {
    let start: CGFloat
    let origin: Int
    let count: Int

    init(start: CGFloat, count: Int) {
        self.count = max(count, 1)
        self.start = start.isFinite ? min(max(start, -0.5), CGFloat(self.count) - 0.5) : 0
        origin = min(max(Int(self.start.rounded()), 0), self.count - 1)
    }

    private func clamp(_ value: CGFloat) -> CGFloat {
        min(CGFloat(min(origin + 1, count - 1)), max(CGFloat(max(0, origin - 1)), value))
    }

    func position(delta: CGFloat) -> CGFloat {
        let raw = start + (delta.isFinite ? delta : 0)
        let edge = clamp(raw)
        // Rubber band only at a physical end of the library, never reveal an
        // unloaded page. Re-grabbing the elastic edge must not snap it inward.
        if raw < 0 || raw > CGFloat(count - 1) {
            let previous = start - clamp(start)
            let spill = raw - edge
            let returning = spill * previous > 0 && abs(spill) < abs(previous)
            if returning { return raw }
            let base = spill * previous > 0 ? previous : 0
            let extra = spill - base
            return edge + base + 0.46 * extra / (1 + 2.8 * abs(extra))
        }
        return edge
    }

    func destination(position: CGFloat, velocity: CGFloat) -> Int {
        guard position.isFinite, velocity.isFinite else { return origin }
        // A short flick still turns a page. An intentional reversal just
        // before lift can pull it back, even past the geometric midpoint.
        let projected = position + min(0.5, max(-0.5, velocity * 0.16))
        return Int(clamp(projected).rounded())
    }
}

// One cubic timing curve per release. Its initial slope carries the finger's
// velocity into the coast, and the final slope is zero. No frame counting.
struct LCHomeCoast {
    let duration: TimeInterval
    let x1: Float
    let y1: Float
    // Let most of the travel happen early, leaving a short, gentle stop.
    // The last control point has y = 1, so terminal velocity stays zero.
    let x2: Float = 0.28

    init(distance: CGFloat, velocity: CGFloat) {
        let length = min(1.5, max(0.001, abs(distance)))
        let forward = max(0, distance < 0 ? -velocity : velocity)
        // Match the time from halfway to 95% of a typical page turn
        // (~0.14 s), independent of how fast the display refreshes.
        let natural = 0.080 + 0.220 * sqrt(length)
        let seconds = max(0.105, forward > 0 ? min(natural, 2.7 * length / forward) : natural)
        duration = TimeInterval(seconds)
        let slope = min(16, forward * seconds / length)
        let x = min(0.11, 0.94 / max(0.01, slope))
        x1 = Float(x)
        y1 = Float(x * slope)
    }

    static func peak(maximum: Int, active: Bool, lowPower: Bool, hot: Bool) -> Int {
        guard active, !lowPower, !hot, maximum > 60 else { return 0 }
        return min(120, maximum)
    }
}
