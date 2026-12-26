// LiveContainer Home • 2026-12-24
// Pan the grid as one layer. The Dock, glass, wallpaper and page indicator
// stay in their own trees. Core Animation runs the entire release, even if
// the main thread is preparing another SwiftUI update.
import SwiftUI
import UIKit

@MainActor
final class LCHomePageSource {
    let make: (Int) -> AnyView
    init<Page: View>(@ViewBuilder make: @escaping (Int) -> Page) {
        self.make = { AnyView(make($0)) }
    }
}

@MainActor
struct LCHomePageTrack: UIViewControllerRepresentable {
    let source: LCHomePageSource
    let selection: LCHomeSelection
    let activity: LCHomePageActivity
    let drag: LCHomeDrag
    let count: Int
    let page: Int
    let rtl: Bool
    let active: Bool

    func makeUIViewController(context: Context) -> LCHomeTrackController {
        LCHomeTrackController()
    }

    func updateUIViewController(_ controller: LCHomeTrackController, context: Context) {
        controller.update(self, animated: !context.transaction.disablesAnimations && context.transaction.animation != nil)
    }

    static func dismantleUIViewController(_ controller: LCHomeTrackController, coordinator: ()) {
        controller.stop()
    }
}

@MainActor
final class LCHomeTrackController: UIViewController, UIGestureRecognizerDelegate {
    private static let coastKey = "LCHomePageCoast"
    private let strip = UIView()
    private var hosts: [Int: UIHostingController<AnyView>] = [:]
    private var input: LCHomePageTrack?
    private var size = CGSize.zero
    private var selected = 0
    private var pan: LCHomePan?
    private var generation = 0
    private var coasting = false
    private let motion = LCHomeMotion()
    private lazy var gesture = UIPanGestureRecognizer(target: self, action: #selector(moved(_:)))

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        view.clipsToBounds = true
        view.addSubview(strip)
        gesture.maximumNumberOfTouches = 1
        gesture.delegate = self
        view.addGestureRecognizer(gesture)
    }

    private func offset(_ position: CGFloat) -> CGFloat {
        guard let input else { return 0 }
        let slot = input.rtl ? CGFloat(input.count - 1) - position : position
        return -slot * size.width
    }

    private func units(_ x: CGFloat) -> CGFloat {
        (input?.rtl == true ? x : -x) / max(1, size.width)
    }

    // Only re-feed hosted grids when the parent supplies a new layout or
    // app list. Observing selection by itself never regenerates the icons.
    func update(_ next: LCHomePageTrack, animated: Bool) {
        loadViewIfNeeded()
        let reset = input?.count != next.count || input?.rtl != next.rtl || input?.active != next.active
        let changed = input?.source !== next.source
        let destination = min(max(0, next.page), next.count - 1)
        input = next
        strip.accessibilityElementsHidden = !next.active
        if changed {
            for (i, host) in hosts where i < next.count {
                host.rootView = next.source.make(i)
            }
        }
        if reset || size != view.bounds.size {
            selected = destination
            relayout()
        } else if selected != destination {
            let from = visiblePosition()
            cancelMotion()
            selected = destination
            prepare(around: selected, keeping: animated && abs(from - CGFloat(selected)) <= 1)
            if animated && abs(from - CGFloat(selected)) <= 1 && next.active {
                settle(from: from, velocity: 0)
            } else {
                place(CGFloat(selected))
            }
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if size != view.bounds.size { relayout() }
    }

    private func relayout() {
        guard let input else { return }
        cancelMotion()
        size = view.bounds.size
        gesture.isEnabled = input.active && size.width > 0
        guard size.width > 0, size.height > 0 else { return }
        let width = CGFloat(input.count) * size.width
        strip.bounds = CGRect(x: 0, y: 0, width: width, height: size.height)
        strip.center = CGPoint(x: width / 2, y: size.height / 2)
        place(CGFloat(selected))
        prepare(around: selected)
    }

    // Bounded live set: current page and both neighbours. Do not mount or
    // discard a controller on a finger-up frame. Prewarm the next neighbour
    // only once the visible coast completes, or when another pan needs it.
    private func prepare(around center: Int, keeping: Bool = false) {
        guard let input, size.width > 0, size.height > 0 else { return }
        let range = max(0, center - 1)...min(input.count - 1, center + 1)
        // Long, uninterrupted runs still have a fixed memory ceiling.
        if !keeping || hosts.count >= 4 {
            for i in hosts.keys.filter({ !range.contains($0) }) {
                guard let host = hosts.removeValue(forKey: i) else { continue }
                host.willMove(toParent: nil)
                host.view.removeFromSuperview()
                host.removeFromParent()
            }
        }
        for i in range {
            let host: UIHostingController<AnyView>
            if let existing = hosts[i] {
                host = existing
            } else {
                host = UIHostingController(rootView: input.source.make(i))
                if #available(iOS 16.4, *) { host.safeAreaRegions = [] }
                addChild(host)
                host.view.backgroundColor = .clear
                host.view.frame = CGRect(origin: .zero, size: size)
                strip.addSubview(host.view)
                host.didMove(toParent: self)
                hosts[i] = host
            }
            let frame = CGRect(x: -offset(CGFloat(i)), y: 0, width: size.width, height: size.height)
            if host.view.frame != frame { host.view.frame = frame }
            let hidden = !input.active || i != selected
            if host.view.accessibilityElementsHidden != hidden { host.view.accessibilityElementsHidden = hidden }
        }
    }

    private func visiblePosition() -> CGFloat {
        let tx = coasting ? strip.layer.presentation()?.affineTransform().tx : nil
        let slot = -(tx ?? strip.transform.tx) / max(1, size.width)
        guard let input else { return CGFloat(selected) }
        return input.rtl ? CGFloat(input.count - 1) - slot : slot
    }

    private func place(_ position: CGFloat) {
        UIView.performWithoutAnimation {
            strip.transform = CGAffineTransform(translationX: offset(position), y: 0)
        }
    }

    private func cancelMotion() {
        generation &+= 1
        coasting = false
        strip.layer.removeAnimation(forKey: Self.coastKey)
        strip.isUserInteractionEnabled = true
        if pan != nil {
            pan = nil
            let activity = input?.activity
            DispatchQueue.main.async { [weak self] in
                if self?.pan == nil { activity?.finishSwipe() }
            }
        }
    }

    func stop() {
        cancelMotion()
        gesture.isEnabled = false
        input = nil
    }

    func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        guard let input, input.active, size.width > 0, !input.drag.isDragging else { return false }
        let v = gesture.velocity(in: view)
        return abs(v.x) > abs(v.y)
    }

    @objc private func moved(_ sender: UIPanGestureRecognizer) {
        guard let input, size.width > 0 else { return }
        if sender.state == .began {
            // The layer model already holds the last destination. A reversal
            // must instead start exactly where the user sees the grid.
            let start = visiblePosition()
            let next = LCHomePan(start: start, count: input.count)
            // Freeze the presentation position and remove the previous
            // coast in one transaction. Keep the first pan sample, even
            // if the gesture interrupted a still-moving page.
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            cancelMotion()
            place(start)
            pan = next
            CATransaction.commit()
            let lower = max(0, next.origin - 1)
            let upper = min(input.count - 1, next.origin + 1)
            if hosts[lower] == nil || hosts[upper] == nil {
                // Add only a missing neighbour. Defer retirement of the
                // page just left until the new movement has settled.
                prepare(around: next.origin, keeping: true)
            }
        }
        guard let pan else { return }
        let raw = sender.translation(in: view).x
        let current = pan.position(delta: units(raw))
        switch sender.state {
        case .began, .changed:
            place(current)
            motion.moved(in: view.window)
            input.activity.swipe(from: pan.origin, count: input.count,
                                 fraction: CGFloat(pan.origin) - current, rtl: false)
        case .ended, .failed, .cancelled:
            self.pan = nil
            let speed = sender.state == .ended ? units(sender.velocity(in: view).x) : 0
            let target = sender.state == .ended ? pan.destination(position: current, velocity: speed) : pan.origin
            selected = target
            settle(from: current, velocity: speed)
            // Report the release in this same event, once the strip owns
            // its animation, before selection can trigger SwiftUI updates.
            motion.moved(in: view.window, ending: true)
            input.selection.page = target
            input.activity.finishSwipe()
        default: break
        }
    }

    private func peak() -> Int {
        LCHomeMotion.peak(in: view.window)
    }

    static func animation(curve: LCHomeCoast, from: CGFloat, to: CGFloat, peak: Int) -> CABasicAnimation {
        let move = CABasicAnimation(keyPath: "transform.translation.x")
        move.fromValue = from
        move.toValue = to
        move.duration = curve.duration
        move.timingFunction = CAMediaTimingFunction(controlPoints: curve.x1, curve.y1, curve.x2, 1)
        if peak > 60 {
            let rate = Float(peak)
            move.preferredFrameRateRange = CAFrameRateRange(minimum: rate, maximum: rate, preferred: rate)
        }
        return move
    }

    private func settle(from start: CGFloat, velocity: CGFloat) {
        let end = CGFloat(selected)
        guard abs(end - start) * size.width > 0.25, view.window != nil, !UIAccessibility.isReduceMotionEnabled else {
            place(end)
            prepare(around: selected)
            return
        }
        let curve = LCHomeCoast(distance: end - start, velocity: velocity)
        let move = Self.animation(curve: curve, from: offset(start), to: offset(end), peak: peak())
        coasting = true
        // Block taps on the not-yet-visible destination. The pan recognizer
        // lives on the viewport, so a second swipe can always take over.
        strip.isUserInteractionEnabled = false
        let ticket = generation
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, self.generation == ticket else { return }
            self.coasting = false
            self.strip.isUserInteractionEnabled = true
            self.prepare(around: self.selected)
        }
        place(end)
        strip.layer.add(move, forKey: Self.coastKey)
        CATransaction.commit()
    }
}
