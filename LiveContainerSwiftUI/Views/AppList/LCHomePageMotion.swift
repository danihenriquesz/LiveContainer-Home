// Geometry and gesture thresholds are shared by the device and standalone tests.
import Foundation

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
