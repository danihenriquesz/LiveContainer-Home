// Page selection changes once on release. Only the small page control
// observes the preview while a finger moves between pages.
import SwiftUI
import UIKit

@MainActor
final class LCHomeSelection: ObservableObject {
    @Published private var index = 0
    var page: Int {
        get { index }
        set { if newValue != index { index = newValue } }
    }
}

@MainActor
final class LCHomePageActivity: ObservableObject {
    @Published private(set) var dots = false
    @Published private(set) var preview: Int?
    @Published private(set) var offset: CGFloat = 0
    @Published private(set) var engaged = false

    private var swipeOrigin: Int?
    private var scrub: LCHomeScrub?
    private var idle: DispatchWorkItem?
    private var editWork: DispatchWorkItem?
    private var hold: DispatchWorkItem?
    private let feedback = UISelectionFeedbackGenerator()

    private func reveal() {
        idle?.cancel()
        idle = nil
        if !dots { dots = true }
    }

    // Only the most recent interaction can return the control to Search.
    func settled(after delay: TimeInterval = 1.18) {
        reveal()
        guard swipeOrigin == nil, scrub == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.swipeOrigin == nil, self.scrub == nil else { return }
            self.dots = false
        }
        idle = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    func swipe(from page: Int, count: Int, fraction: CGFloat, rtl: Bool) {
        guard count > 1, scrub == nil else { return }
        if swipeOrigin == nil {
            swipeOrigin = page
            reveal()
        }
        let next = LCHomeScrub.preview(start: swipeOrigin ?? page, count: count, fraction: fraction, rtl: rtl)
        if preview != next { preview = next }
    }

    func finishSwipe() {
        guard swipeOrigin != nil else { return }
        swipeOrigin = nil
        preview = nil
        settled()
    }

    func begin(page: Int, count: Int, rtl: Bool, edit: @escaping () -> Void) {
        cancel()
        scrub = LCHomeScrub(start: page, count: count, rtl: rtl)
        let item = DispatchWorkItem { [weak self] in
            guard let self, let scrub = self.scrub, !scrub.moved, !scrub.rejected else { return }
            self.reset()
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            edit()
        }
        editWork = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.58, execute: item)
        guard count > 1 else { return }
        feedback.prepare()
        let work = DispatchWorkItem { [weak self] in
            guard let self, let scrub = self.scrub, !scrub.rejected else { return }
            self.engage()
        }
        hold = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.23, execute: work)
    }

    private func engage() {
        hold?.cancel()
        hold = nil
        if !engaged {
            engaged = true
            reveal()
        }
    }

    func move(_ delta: CGPoint, select: (Int) -> Void) {
        guard var gesture = scrub else { return }
        let previous = gesture.page
        gesture.update(x: delta.x, y: delta.y)
        if abs(delta.x) > 6 || abs(delta.y) > 6 { editWork?.cancel() }
        scrub = gesture
        guard gesture.moved, gesture.count > 1 else { return }
        engage()
        let nextOffset = LCHomeScrub.offset(delta.x)
        if nextOffset != offset { offset = nextOffset }
        if gesture.page != previous {
            preview = gesture.page
            feedback.selectionChanged()
            feedback.prepare()
            select(gesture.page)
        }
    }

    func finish(inside: Bool, duration: TimeInterval, commit: (Int) -> Void, search: () -> Void) {
        guard let gesture = scrub else { return }
        let tap = gesture.isSearchTap(inside: inside, duration: duration)
        hold?.cancel()
        hold = nil
        if gesture.moved { commit(gesture.page) }
        editWork?.cancel()
        editWork = nil
        scrub = nil
        preview = nil
        engaged = false
        offset = 0
        if tap { reset(); search() }
        else if dots { settled() }
    }

    func cancel() {
        hold?.cancel()
        hold = nil
        idle?.cancel()
        idle = nil
        editWork?.cancel()
        editWork = nil
        scrub = nil
        swipeOrigin = nil
        preview = nil
        engaged = false
        offset = 0
    }

    func reset() {
        cancel()
        dots = false
    }
}

// Observe the native pan simultaneously, including a swipe that springs back
// without changing the selection. GestureState also resets on cancellation.
struct LCHomeSwipeObserver: ViewModifier {
    let activity: LCHomePageActivity
    let drag: LCHomeDrag
    let page: Int
    let count: Int
    let width: CGFloat
    @Environment(\.layoutDirection) private var direction
    @GestureState private var active = false

    func body(content: Content) -> some View {
        content.simultaneousGesture(
            DragGesture(minimumDistance: 8, coordinateSpace: .global)
                .updating($active) { _, flag, _ in if !flag { flag = true } }
                .onChanged { value in
                    let delta = value.translation
                    guard !drag.isDragging, abs(delta.width) > abs(delta.height), width > 0 else { return }
                    drag.pageMoved()
                    activity.swipe(from: page, count: count, fraction: delta.width / width,
                                   rtl: direction == .rightToLeft)
                }
                .onEnded { value in
                    let delta = value.translation
                    if !drag.isDragging && abs(delta.width) > abs(delta.height) { drag.pageMoved(ending: true) }
                    activity.finishSwipe()
                },
            including: count > 1 ? .all : .subviews
        )
        .onChange(of: active) { if !$0 { activity.finishSwipe() } }
    }
}

struct LCHomePageDots: View {
    let plan: LCHomePages
    let current: Int
    let ink: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 7.5) {
            ForEach(plan.dots(around: current), id: \.self) { i in
                Circle()
                    .fill(ink.opacity(current == i ? 1 : 0.46))
                    .frame(width: 6.5, height: 6.5)
                    .scaleEffect(LCHomeScrub.scale(dot: i, current: current))
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.13), value: current)
        .accessibilityHidden(true)
    }
}

struct LCHomeSearchLabel: View {
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass").font(.system(size: 11, weight: .semibold))
            Text("lc.home.search".loc).font(.system(size: 12, weight: .medium))
                .lineLimit(1).minimumScaleFactor(0.8)
        }
    }
}

struct LCHomePageControl: View {
    let plan: LCHomePages
    let style: LCHomeLauncherStyle
    let darkInk: Bool
    let editing: Bool
    @ObservedObject var activity: LCHomePageActivity
    @ObservedObject var selection: LCHomeSelection
    private var page: Int {
        get { selection.page }
        nonmutating set { selection.page = newValue }
    }
    let interactive: Bool
    let longPress: () -> Void
    let search: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @Environment(\.layoutDirection) private var direction

    private var current: Int { min(max(0, page), plan.count - 1) }

    var body: some View {
        let moving = activity.engaged && !reduceMotion
        let showing = editing || activity.dots
        let ink = darkInk ? Color(white: 0.15) : Color.white
        let highlighted = min(activity.preview ?? current, plan.count - 1)
        let spring: Animation? = reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.81)

        // Keep the 44pt hit area fixed while the visible surface stretches.
        // The text and the dots share a center and never stretch with it.
        ZStack {
            LCHomeSearchLabel()
                .accessibilityHidden(true)
                .foregroundColor(ink.opacity(style == .glass ? 0.85 : 0.94))
                .opacity(showing ? 0 : 1)
                .scaleEffect(showing && !reduceMotion ? 0.87 : 1)
            LCHomePageDots(plan: plan, current: highlighted, ink: ink)
                .opacity(showing ? 1 : 0)
                .scaleEffect(showing || reduceMotion ? 1 : 0.8)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.17), value: showing)
        .padding(.horizontal, style == .glass ? 9 : 12)
        .frame(minWidth: style == .glass ? 84 : 78, minHeight: style == .glass ? 32 : 30)
        .background {
            LCHomeSurface(style: style, role: .indicator, shape: Capsule(), darkInk: darkInk,
                          lean: moving ? activity.offset / 17 : 0)
                .scaleEffect(x: moving ? 1.10 : 1, y: moving ? 0.94 : 1)
                .animation(spring, value: moving)
        }
        .offset(x: moving ? activity.offset : 0)
        .animation(activity.engaged ? nil : spring, value: activity.engaged)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .overlay {
            // The accessibility element is the actual 44 pt UIKit control.
            // Optical layers can draw a wallpaper much larger than its bounds.
            if interactive {
                LCHomeBarTouch(page: current, count: plan.count, begin: {
                    activity.begin(page: current, count: plan.count, rtl: direction == .rightToLeft, edit: longPress)
                }, move: { activity.move($0, select: scrubToPage) },
                   end: { activity.finish(inside: $0, duration: $1, commit: scrubToPage, search: search) },
                   activate: { activity.reset(); search() }, adjust: select)
            }
        }
        .onChange(of: page) { _ in if plan.count > 1 { activity.settled() } }
        .onChange(of: editing) { if !$0 { activity.settled(after: 0.78) } }
        .onChange(of: plan.count) { _ in activity.reset() }
        .onChange(of: phase) { if $0 != .active { activity.reset() } }
        .onDisappear { activity.reset() }
    }

    // A native animated page turn on iOS 18 may finish after the next two
    // crossings and write its old destination into the binding. While the
    // finger owns the bar, follow its page directly and recheck on lift.
    // Regular page swipes, dot transitions and the capsule spring stay animated.
    private func scrubToPage(_ next: Int) {
        guard next != page, next >= 0, next < plan.count else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) { page = next }
    }

    private func select(_ next: Int) {
        guard next != page, next >= 0, next < plan.count else { return }
        let animate = !reduceMotion && abs(next - page) == 1
        withAnimation(animate ? .easeOut(duration: 0.19) : nil) { page = next }
    }
}

// One touch stream owns tap, hold and scrub. No second Button can fire when
// the finger returns to the starting point or a system gesture interrupts it.
private struct LCHomeBarTouch: UIViewRepresentable {
    let page: Int
    let count: Int
    let begin: () -> Void
    let move: (CGPoint) -> Void
    let end: (Bool, TimeInterval) -> Void
    let activate: () -> Void
    let adjust: (Int) -> Void

    final class Control: UIControl {
        var input: LCHomeBarTouch?
        private var start = CGPoint.zero
        private var downTime: TimeInterval = 0
        private let motion = LCHomeMotion()

        override func accessibilityActivate() -> Bool {
            guard let input else { return false }
            input.activate()
            return true
        }
        override func accessibilityIncrement() {
            if let input { input.adjust(input.page + 1) }
        }
        override func accessibilityDecrement() {
            if let input { input.adjust(input.page - 1) }
        }

        override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
            start = touch.location(in: window)
            downTime = touch.timestamp
            input?.begin()
            return true
        }
        override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
            let at = touch.location(in: window)
            if abs(at.x - start.x) > 5 { motion.moved(in: window, ending: touch.phase == .ended) }
            input?.move(CGPoint(x: at.x - start.x, y: at.y - start.y))
            return true
        }
        override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
            if let touch {
                _ = continueTracking(touch, with: event)
                input?.end(bounds.contains(touch.location(in: self)), touch.timestamp - downTime)
            } else { input?.end(false, 0) }
        }
        override func cancelTracking(with event: UIEvent?) { input?.end(false, 0) }
    }

    func makeUIView(context: Context) -> Control {
        let control = Control(frame: .zero)
        control.isAccessibilityElement = true
        control.accessibilityIdentifier = "home.search"
        control.accessibilityLabel = "lc.home.search".loc
        control.accessibilityHint = LCHomeLookText.label("barHint", "Tap to search or slide to change pages.")
        return control
    }

    func updateUIView(_ view: Control, context: Context) {
        view.input = self
        view.accessibilityTraits = count > 1 ? [.button, .adjustable] : .button
        view.accessibilityValue = "\(page + 1) / \(count)"
    }
    static func dismantleUIView(_ view: Control, coordinator: ()) { view.input = nil }
}
