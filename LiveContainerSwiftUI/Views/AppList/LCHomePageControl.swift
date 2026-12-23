// The grid still pages with the system TabView. Only this small control
// observes continuous motion. No icon views need updating between crossings.
import SwiftUI
import UIKit

@MainActor
final class LCHomePageActivity: ObservableObject {
    @Published private(set) var dots = false
    @Published private(set) var preview: Int?
    @Published private(set) var offset: CGFloat = 0
    @Published private(set) var engaged = false

    private var swipeOrigin: Int?
    private var scrub: LCHomeScrub?
    private var idle: DispatchWorkItem?
    private var hold: DispatchWorkItem?
    private let feedback = UISelectionFeedbackGenerator()

    private func reveal() {
        idle?.cancel()
        idle = nil
        if !dots { dots = true }
    }

    // Only the most recent interaction can return the control to Search.
    func settled() {
        reveal()
        guard swipeOrigin == nil, scrub == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.swipeOrigin == nil, self.scrub == nil else { return }
            self.dots = false
        }
        idle = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.18, execute: work)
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

    func begin(page: Int, count: Int, rtl: Bool) {
        cancel()
        scrub = LCHomeScrub(start: page, count: count, rtl: rtl)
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

    func finish(inside: Bool, commit: (Int) -> Void, search: () -> Void) {
        guard let gesture = scrub else { return }
        let tap = inside && !gesture.moved && !gesture.rejected && !engaged
        hold?.cancel()
        hold = nil
        if gesture.moved { commit(gesture.page) }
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
                .updating($active) { _, flag, _ in flag = true }
                .onChanged { value in
                    let delta = value.translation
                    guard !drag.isDragging, abs(delta.width) > abs(delta.height), width > 0 else { return }
                    activity.swipe(from: page, count: count, fraction: delta.width / width,
                                   rtl: direction == .rightToLeft)
                }
                .onEnded { _ in activity.finishSwipe() },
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
    @ObservedObject var activity: LCHomePageActivity
    @Binding var page: Int
    let search: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @Environment(\.layoutDirection) private var direction

    private var current: Int { min(max(0, page), plan.count - 1) }

    var body: some View {
        let moving = activity.engaged && !reduceMotion
        let showing = activity.dots && plan.count > 1
        let ink = darkInk ? Color(white: 0.15) : Color.white
        let highlighted = min(activity.preview ?? current, plan.count - 1)
        let spring: Animation? = reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.81)

        // Keep the 44pt hit area fixed while the visible surface stretches.
        // The text and the dots share a center and never stretch with it.
        ZStack {
            LCHomeSearchLabel()
                .foregroundColor(ink.opacity(style == .glass ? 0.85 : 0.94))
                .opacity(showing ? 0 : 1)
                .scaleEffect(showing && !reduceMotion ? 0.87 : 1)
            LCHomePageDots(plan: plan, current: highlighted, ink: ink)
                .opacity(showing ? 1 : 0)
                .scaleEffect(showing || reduceMotion ? 1 : 0.8)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.17), value: showing)
        .padding(.horizontal, 12)
        .frame(minWidth: 78, minHeight: 30)
        .background {
            LCHomeSurface(style: style, role: .indicator, shape: Capsule(), darkInk: darkInk,
                          lean: moving ? activity.offset / 17 : 0)
                .scaleEffect(x: moving ? 1.10 : 1, y: moving ? 0.94 : 1)
                .animation(spring, value: moving)
        }
        .offset(x: moving ? activity.offset : 0)
        .animation(activity.engaged ? nil : spring, value: activity.engaged)
        .frame(minHeight: 44)
        .overlay {
            LCHomeBarTouch(begin: {
                activity.begin(page: current, count: plan.count, rtl: direction == .rightToLeft)
            }, move: { activity.move($0, select: scrubToPage) },
               end: { activity.finish(inside: $0, commit: scrubToPage, search: search) })
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("lc.home.search".loc)
        .accessibilityValue("\(current + 1) / \(plan.count)")
        .accessibilityHint(LCHomeLookText.label("barHint", "Tap to search or slide to change pages."))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("home.search")
        .accessibilityAction { activity.reset(); search() }
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: select(min(current + 1, plan.count - 1))
            case .decrement: select(max(current - 1, 0))
            @unknown default: break
            }
        }
        .onChange(of: page) { _ in if plan.count > 1 { activity.settled() } }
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
    let begin: () -> Void
    let move: (CGPoint) -> Void
    let end: (Bool) -> Void

    final class Control: UIControl {
        var input: LCHomeBarTouch?
        private var start = CGPoint.zero
        override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
            start = touch.location(in: window)
            input?.begin()
            return true
        }
        override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
            let at = touch.location(in: window)
            input?.move(CGPoint(x: at.x - start.x, y: at.y - start.y))
            return true
        }
        override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
            if let touch {
                _ = continueTracking(touch, with: event)
                input?.end(bounds.contains(touch.location(in: self)))
            } else { input?.end(false) }
        }
        override func cancelTracking(with event: UIEvent?) { input?.end(false) }
    }

    func makeUIView(context: Context) -> Control {
        let control = Control(frame: .zero)
        control.isAccessibilityElement = false
        control.accessibilityElementsHidden = true
        return control
    }

    func updateUIView(_ view: Control, context: Context) { view.input = self }
    static func dismantleUIView(_ view: Control, coordinator: ()) { view.input = nil }
}
