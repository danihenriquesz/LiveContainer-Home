// Local launcher moves only. UIKit tracks a single lifted image, including
// across pages. SwiftUI receives one edit on release, never per finger movement.
import SwiftUI
import UIKit

// Reuse existing launcher gesture callbacks and their actual window.
// Avoid both a second pan recognizer and a notification on every frame.
@MainActor
final class LCHomeMotion {
    private var nextSignal: TimeInterval = 0

    func moved(in window: UIWindow?, ending: Bool = false) {
        guard #available(iOS 18.0, *), let window else { return }
        let now = CACurrentMediaTime()
        guard ending || now >= nextSignal else { return }
        nextSignal = now + 0.12
        NotificationCenter.default.post(name: Notification.Name("LCHomeInteractiveMotion"), object: window)
    }
}

struct LCHomeDragSite {
    let owner: LCHomeDrag
    let id: String
    let zone: LCHomeZone
    let turnPage: (Int) -> Void
    let receive: (String, LCHomeDrop) -> Void
}

// A single long press owns the whole interaction. Movement commits to dragging,
// even if the finger returns to the source. A stationary release opens the menu.
// A regular tap still goes through the original .touchUpInside action.
class LCHomeDragControl: UIControl {
    var actions: (() -> UIMenu?)? {
        didSet {
            if oldValue == nil {
                accessibilityCustomActions = [UIAccessibilityCustomAction(name: "lc.home.more".loc) { [weak self] _ in
                    self?.showMenu()
                    return true
                }]
            }
        }
    }

    var site: LCHomeDragSite? {
        didSet {
            // Search results cannot be dragged, so retain UIKit's native hold.
            if isContextMenuInteractionEnabled != (site == nil) { isContextMenuInteractionEnabled = site == nil }
            if oldValue?.owner === site?.owner { return }
            oldValue?.owner.unregister(self)
            if window != nil { site?.owner.register(self) }
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { site?.owner.register(self) }
        else { site?.owner.unregister(self) }
    }

    override func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
        configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
        guard site == nil else { return nil }
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            self?.actions?()
        }
    }

    private final class MenuAnchor: UIButton {
        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { false }
        override func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                willEndFor configuration: UIContextMenuConfiguration, animator: UIContextMenuInteractionAnimating?) {
            super.contextMenuInteraction(interaction, willEndFor: configuration, animator: animator)
            if let animator { animator.addCompletion { [weak self] in self?.removeFromSuperview() } }
            else { removeFromSuperview() }
        }
    }

    func showMenu() {
        guard window != nil, isEnabled, let menu = actions?() else { return }
        if #available(iOS 17.4, *) {
            // Use a separate menu anchor so opening it can never trigger a launch.
            let anchor = MenuAnchor(frame: bounds)
            anchor.accessibilityElementsHidden = true
            anchor.isAccessibilityElement = false
            anchor.menu = menu
            anchor.showsMenuAsPrimaryAction = true
            addSubview(anchor)
            anchor.performPrimaryAction()
        } else {
            showActions(menu)
        }
    }

    // Before performPrimaryAction(), present the same actions in a system sheet.
    // Preserve submenus, selection and confirmation handlers from the banner.
    private func showActions(_ menu: UIMenu) {
        guard let window else { return }
        var host = window.rootViewController
        while let next = host?.presentedViewController { host = next }
        let sheet = UIAlertController(title: menu.title.isEmpty ? accessibilityLabel : menu.title, message: nil, preferredStyle: .actionSheet)
        func append(_ item: UIMenuElement) {
            if let child = item as? UIMenu {
                if child.options.contains(.displayInline) { child.children.forEach(append) }
                else {
                    sheet.addAction(UIAlertAction(title: child.title, style: .default) { [weak self] _ in
                        self?.showActions(child)
                    })
                }
            } else if let action = item as? UIAction, !action.attributes.contains(.hidden) {
                let title = action.state == .on ? "✓ " + action.title : action.title
                let style: UIAlertAction.Style = action.attributes.contains(.destructive) ? .destructive : .default
                let row = UIAlertAction(title: title, style: style) { _ in
                    let sender = UIControl()
                    sender.addAction(action, for: .primaryActionTriggered)
                    sender.sendActions(for: .primaryActionTriggered)
                }
                row.isEnabled = !action.attributes.contains(.disabled)
                sheet.addAction(row)
            }
        }
        menu.children.forEach(append)
        sheet.addAction(UIAlertAction(title: "lc.common.cancel".loc, style: .cancel))
        sheet.popoverPresentationController?.sourceView = self
        sheet.popoverPresentationController?.sourceRect = bounds
        host?.present(sheet, animated: true)
    }

    // Freeze the artwork once. The original controller can be recycled on a
    // different page while the drag preview is still being displayed.
    func artwork() -> UIImage {
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = window?.screen.scale ?? traitCollection.displayScale
        return UIGraphicsImageRenderer(bounds: bounds, format: format).image { context in
            layer.render(in: context.cgContext)
        }
    }
}

// These non-interactive markers describe the current page and the empty part
// of its last row without blocking taps, search, or the native page swipe.
final class LCHomePageBounds: UIView {
    weak var owner: LCHomeDrag?
    var zone: LCHomeZone = .grid
    var last: String?
    var acceptsNew = true
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { owner?.pages.add(self) }
        else { owner?.pages.remove(self) }
    }
}

struct LCHomeDropArea: UIViewRepresentable {
    let drag: LCHomeDrag
    let zone: LCHomeZone
    let last: String?
    var acceptsNew = true
    func makeUIView(context: Context) -> LCHomePageBounds {
        let area = LCHomePageBounds()
        area.owner = drag
        area.isUserInteractionEnabled = false
        area.accessibilityElementsHidden = true
        return area
    }
    func updateUIView(_ area: LCHomePageBounds, context: Context) {
        area.zone = zone
        area.last = last
        area.acceptsNew = acceptsNew
    }
}

@MainActor
final class LCHomeDrag: NSObject, ObservableObject, UIGestureRecognizerDelegate {
    @MainActor private final class Token {
        let site: LCHomeDragSite
        let lifted: UIView
        weak var control: LCHomeDragControl?
        let origin: CGPoint
        let start: CGPoint
        let rtl: Bool
        var moving = false
        var landing: CGPoint?
        var grouping = false

        init(site: LCHomeDragSite, control: LCHomeDragControl, window: UIWindow, start: CGPoint) {
            self.site = site
            self.control = control
            self.start = start
            let frame = control.convert(control.bounds, to: window)
            origin = CGPoint(x: frame.midX, y: frame.midY)
            rtl = control.effectiveUserInterfaceLayoutDirection == .rightToLeft
            lifted = UIView(frame: frame)
            lifted.isUserInteractionEnabled = false
            lifted.accessibilityElementsHidden = true
            let image = UIImageView(image: control.artwork())
            image.frame = lifted.bounds
            image.contentMode = .scaleAspectFill
            image.layer.cornerCurve = .continuous
            image.layer.cornerRadius = frame.width * 0.224
            image.clipsToBounds = true
            lifted.addSubview(image)
            lifted.layer.shadowPath = UIBezierPath(roundedRect: image.bounds, cornerRadius: image.layer.cornerRadius).cgPath
            lifted.layer.shadowOpacity = 0.27
            lifted.layer.shadowOffset = CGSize(width: 0, height: 5)
            lifted.layer.shadowRadius = 9
            window.addSubview(lifted)
            if !UIAccessibility.isReduceMotionEnabled {
                UIView.animate(withDuration: 0.14, delay: 0, options: [.allowUserInteraction, .curveEaseOut]) {
                    self.lifted.transform = CGAffineTransform(scaleX: 1.13, y: 1.13)
                }
            }
        }

        func finish(accepted: Bool, immediately: Bool = false) {
            let view = lifted
            if control?.site?.id == site.id { control?.alpha = 1 }
            guard !immediately, !UIAccessibility.isReduceMotionEnabled else { view.removeFromSuperview(); return }
            let scale: CGFloat = accepted && grouping ? 0.25 : 1
            let target = accepted ? (landing ?? view.center) : origin
            UIView.animate(withDuration: accepted ? 0.23 : 0.18, delay: 0,
                           options: [.beginFromCurrentState, .curveEaseOut, .allowUserInteraction]) {
                view.center = target
                view.transform = CGAffineTransform(scaleX: scale, y: scale)
                view.alpha = 0
            } completion: { _ in view.removeFromSuperview() }
        }
    }

    private struct Target {
        let action: LCHomeDrop
        let frame: CGRect
        let control: LCHomeDragControl?
    }

    fileprivate let pages = NSHashTable<LCHomePageBounds>.weakObjects()
    private let controls = NSHashTable<LCHomeDragControl>.weakObjects()
    private struct Slot {
        let control: LCHomeDragControl
        let frame: CGRect
    }
    private weak var measuredPage: LCHomePageBounds?
    private var measuredFrame = CGRect.null
    private var slots: [Slot] = []
    private lazy var hold: UILongPressGestureRecognizer = {
        let press = UILongPressGestureRecognizer(target: self, action: #selector(handleHold(_:)))
        press.minimumPressDuration = 0.37
        press.allowableMovement = 12
        press.cancelsTouchesInView = true
        press.delegate = self
        return press
    }()
    private weak var candidate: LCHomeDragControl?
    private var start: CGPoint = .zero
    private let feedback = UISelectionFeedbackGenerator()
    private let indicator = UIView()
    private var active: Token?
    private weak var highlighted: UIView?
    private var lastAction: LCHomeDrop?
    private var edge = 0
    private var turn: DispatchWorkItem?
    var isDragging: Bool { active != nil }
    private let motion = LCHomeMotion()

    func pageMoved(ending: Bool = false) {
        motion.moved(in: hold.view as? UIWindow, ending: ending)
    }

    func register(_ icon: LCHomeDragControl) {
        controls.add(icon)
        if let window = icon.window, hold.view !== window { window.addGestureRecognizer(hold) }
        invalidateSlots()
    }

    func unregister(_ icon: LCHomeDragControl) {
        controls.remove(icon)
        if controls.count == 0 && active == nil { hold.view?.removeGestureRecognizer(hold) }
        invalidateSlots()
    }

    private func invalidateSlots() {
        measuredPage = nil
        slots.removeAll(keepingCapacity: true)
    }

    // Work in window coordinates once per page, not once per icon on every
    // touch update. Rebuild when UIKit swaps pages or changes their bounds.
    private func measure(_ area: LCHomePageBounds, in window: UIView) {
        let rect = area.convert(area.bounds, to: window)
        guard measuredPage !== area || measuredFrame != rect else { return }
        measuredPage = area
        measuredFrame = rect
        slots = controls.allObjects.compactMap { icon -> Slot? in
            guard icon.window === window, icon.site?.zone == area.zone, !icon.isHidden else { return nil }
            let frame = icon.convert(icon.bounds, to: window)
            guard !frame.isEmpty, rect.contains(CGPoint(x: frame.midX, y: frame.midY)) else { return nil }
            return Slot(control: icon, frame: frame)
        }.sorted { a, b in
            if a.frame.midY != b.frame.midY { return a.frame.midY < b.frame.midY }
            return area.effectiveUserInterfaceLayoutDirection == .rightToLeft
                ? a.frame.midX > b.frame.midX : a.frame.midX < b.frame.midX
        }
    }

    // The recognizer belongs to the window so a recycled page cannot cancel
    // the drag. It ignores every touch outside this launcher's own controls.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard gestureRecognizer === hold, active == nil else { return false }
        var view = touch.view
        while let current = view {
            if let icon = current as? LCHomeDragControl, icon.site?.owner === self, icon.isEnabled {
                candidate = icon
                start = touch.location(in: hold.view)
                return true
            }
            view = current.superview
        }
        return false
    }

    @objc private func handleHold(_ gesture: UILongPressGestureRecognizer) {
        guard let window = gesture.view as? UIWindow else { cancel(); return }
        let point = gesture.location(in: window)
        switch gesture.state {
        case .began:
            guard let icon = candidate, icon.window === window, let site = icon.site,
                  site.owner === self, icon.isEnabled, !icon.bounds.isEmpty else { return }
            icon.cancelTracking(with: nil)
            icon.isHighlighted = false
            active = Token(site: site, control: icon, window: window, start: start)
            feedback.selectionChanged()
            feedback.prepare()
        case .changed, .ended:
            guard let token = active else { return }
            let dx = point.x - token.start.x
            let dy = point.y - token.start.y
            if !token.moving && dx * dx + dy * dy >= 81 {
                token.moving = true
                token.control?.alpha = 0.28
            }
            if token.moving {
                motion.moved(in: window, ending: gesture.state == .ended)
                token.lifted.center = CGPoint(x: token.origin.x + dx, y: token.origin.y + dy - 5)
                trackEdge(point.x, in: window, token: token)
                let target = target(for: token, at: point, in: window)
                if gesture.state == .ended {
                    if let target { remember(target, for: token) }
                    reset()
                    token.finish(accepted: target != nil)
                    if let target { token.site.receive(token.site.id, target.action) }
                } else {
                    highlight(target)
                }
            } else if gesture.state == .ended {
                let icon = token.control
                reset()
                token.finish(accepted: false, immediately: true)
                if icon?.site?.id == token.site.id { icon?.showMenu() }
            }
        case .cancelled, .failed: cancel()
        default: break
        }
    }

    private func trackEdge(_ x: CGFloat, in window: UIWindow, token: Token) {
        let side = x < 22 ? -1 : (x > window.bounds.width - 22 ? 1 : 0)
        guard side != edge else { return }
        cancelTurn()
        guard side != 0 else { return }
        edge = side
        let work = DispatchWorkItem { [weak self, weak token] in
            guard let self, let token, self.active === token, self.edge == side else { return }
            self.highlight(nil)
            self.invalidateSlots()
            token.site.turnPage(token.rtl ? -side : side)
        }
        turn = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.48, execute: work)
    }

    private func cancelTurn() {
        turn?.cancel()
        turn = nil
        edge = 0
    }

    func cancel() {
        active?.finish(accepted: false, immediately: true)
        reset()
    }

    private func reset() {
        cancelTurn()
        highlight(nil)
        active = nil
        candidate = nil
        invalidateSlots()
        if controls.count == 0 { hold.view?.removeGestureRecognizer(hold) }
    }

    private func target(for token: Token, at point: CGPoint, in window: UIView) -> Target? {
        guard window.bounds.contains(point) else { return nil }
        let source = token.site
        var area: LCHomePageBounds?
        for page in pages.allObjects where page.window === window {
            if case .folder = source.zone {
                guard page.zone == source.zone else { continue }
            } else if case .folder = page.zone { continue }
            let rect = page.convert(page.bounds, to: window)
            if rect.contains(point) { area = page; break }
        }
        guard let area else {
            if case .folder(let id) = source.zone {
                return Target(action: .takeOut(id), frame: .zero, control: nil)
            }
            return nil
        }

        let zone = area.zone
        measure(area, in: window)
        var nearest: LCHomeDragControl?
        var frame = CGRect.zero
        var best = CGFloat.infinity
        for slot in slots {
            let bounds = slot.frame
            guard abs(point.y - bounds.midY) <= bounds.height * 0.86 else { continue }
            let distance = abs(point.x - bounds.midX)
            if distance < best && distance <= bounds.width * 0.94 {
                nearest = slot.control
                frame = bounds
                best = distance
            }
        }
        if let nearest, let id = nearest.site?.id {
            let fraction = (point.x - frame.minX) / frame.width
            guard let action = LCHomeDrop.resolve(source: source.id, from: source.zone, onto: id,
                                                   in: zone, fraction: token.rtl ? 1 - fraction : fraction) else { return nil }
            if case .move = action, !area.acceptsNew, zone != source.zone { return nil }
            return Target(action: action, frame: frame, control: nearest)
        }
        guard (area.acceptsNew || zone == source.zone), source.id != area.last else { return nil }
        // Empty cells append on this page. Don't move a tile to the end of
        // the page simply because the finger stopped between two full rows.
        let last = slots.last { $0.control.site?.id == area.last }
        if let last {
            let end = last.frame
            guard point.y > end.maxY || (point.y >= end.minY && (token.rtl ? point.x < end.minX : point.x > end.maxX)) else { return nil }
            frame = end
        }
        return Target(action: .move(zone, area.last, .after), frame: frame, control: last?.control)
    }

    private func remember(_ target: Target, for token: Token) {
        var frame = target.frame
        // When an app disappears into a new folder, the cells after it
        // shift one position. Land the preview on the final cell.
        if let to = slots.firstIndex(where: { $0.control === target.control }),
           let from = slots.firstIndex(where: { $0.control.site?.id == token.site.id }) {
            switch target.action {
            case .group where from < to, .move(_, _, .before) where from < to:
                frame = slots[to - 1].frame
            case .move(_, _, .after) where from > to:
                frame = slots[to + 1].frame
            default: break
            }
        }
        token.grouping = false
        token.landing = frame.isEmpty ? nil : CGPoint(x: frame.midX, y: frame.midY)
        if case .group = target.action {
            token.grouping = true
            token.landing = CGPoint(x: frame.midX, y: frame.minY + frame.height * 0.21)
        }
    }

    private func highlight(_ target: Target?) {
        guard target?.action != lastAction || highlighted !== target?.control else { return }
        highlighted?.layer.removeAnimation(forKey: "home.drop")
        indicator.removeFromSuperview()
        lastAction = target?.action
        highlighted = target?.control
        guard let target, let window = hold.view else { return }
        feedback.selectionChanged()
        feedback.prepare()
        indicator.isUserInteractionEnabled = false
        indicator.backgroundColor = .white
        indicator.layer.shadowColor = UIColor.black.cgColor
        indicator.layer.shadowOpacity = 0.32
        indicator.layer.shadowRadius = 3
        indicator.layer.shadowOffset = .zero
        indicator.layer.cornerRadius = 1.5
        switch target.action {
        case .group:
            guard let view = target.control else { return }
            let pulse = CABasicAnimation(keyPath: UIAccessibility.isReduceMotionEnabled ? "opacity" : "transform.scale")
            pulse.fromValue = 1
            pulse.toValue = UIAccessibility.isReduceMotionEnabled ? 0.65 : 1.12
            pulse.duration = 0.14
            pulse.timingFunction = CAMediaTimingFunction(name: .easeOut)
            pulse.fillMode = .forwards
            pulse.isRemovedOnCompletion = false
            view.layer.add(pulse, forKey: "home.drop")
        case .move(_, _, let edge):
            let f = target.frame
            guard !f.isEmpty else { return }
            if edge == .at {
                indicator.frame = f.insetBy(dx: -3, dy: -3)
                indicator.layer.cornerRadius = f.width * 0.24
                indicator.backgroundColor = .clear
                indicator.layer.borderWidth = 2
                indicator.layer.borderColor = UIColor.white.cgColor
            } else {
                let left = (edge == .before) != (active?.rtl == true)
                indicator.layer.borderWidth = 0
                indicator.frame = CGRect(x: left ? f.minX - 7 : f.maxX + 4, y: f.minY, width: 3, height: f.height)
            }
            window.addSubview(indicator)
        case .takeOut: break
        }
    }
}
