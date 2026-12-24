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
    let leaveFolder: () -> Void
    let turnPage: (Int) -> Void
    let receive: (String, LCHomeDrop) -> Void
}

// A single long press owns the whole interaction. Movement commits to dragging,
// even if the finger returns to the source. A stationary release opens the menu.
// A regular tap still goes through the original .touchUpInside action.
class LCHomeDragControl: UIControl {
    var requestRemoval: (() -> Void)?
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

// Empty-space gestures live behind the tiles and inside the current page.
// A swipe cancels the hold. Search and presented sheets have no edit target.
final class LCHomePageBounds: UIView {
    weak var owner: LCHomeDrag?
    var zone: LCHomeZone = .grid
    var slots: LCHomeSlots?
    var acceptsNew = true
    override init(frame: CGRect) {
        super.init(frame: frame)
        let press = UILongPressGestureRecognizer(target: self, action: #selector(start(_:)))
        press.minimumPressDuration = 0.48
        press.allowableMovement = 10
        let tap = UITapGestureRecognizer(target: self, action: #selector(end))
        tap.require(toFail: press)
        addGestureRecognizer(press)
        addGestureRecognizer(tap)
        accessibilityElementsHidden = true
    }
    required init?(coder: NSCoder) { nil }
    @objc private func start(_ press: UILongPressGestureRecognizer) {
        if press.state == .began { owner?.setEditing(true) }
    }
    @objc private func end() {
        guard owner?.isDragging == false else { return }
        owner?.setEditing(false)
    }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { owner?.pages.add(self) }
        else { owner?.pages.remove(self) }
    }
}

struct LCHomeDropArea: UIViewRepresentable {
    let drag: LCHomeDrag
    let zone: LCHomeZone
    let slots: LCHomeSlots
    var acceptsNew = true
    var enabled = true
    func makeUIView(context: Context) -> LCHomePageBounds {
        let area = LCHomePageBounds(frame: .zero)
        area.owner = drag
        return area
    }
    func updateUIView(_ area: LCHomePageBounds, context: Context) {
        area.zone = zone
        area.slots = enabled ? slots : nil
        area.acceptsNew = acceptsNew
        area.isUserInteractionEnabled = enabled && zone != .dock
    }
}

// Only tiles observe vacancy changes. The wallpaper, app catalogue and
// native page track never receive a stream of finger positions.
@MainActor
final class LCHomeReflow: ObservableObject {
    @Published var lifted: String?
    @Published var grouping: String?
    @Published private(set) var offsets: [String: CGSize] = [:]
    func shift(_ next: [String: CGSize], animated: Bool = true) {
        guard offsets != next else { return }
        if animated && !UIAccessibility.isReduceMotionEnabled {
            withAnimation(.spring(response: 0.245, dampingFraction: 0.87)) { offsets = next }
        } else {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) { offsets = next }
        }
    }
}

// Move the complete tile, including the caption and badge. The reference
// rocks ~2 degrees at 3.91 Hz with a separate 3.52 Hz vertical drift.
// Offset the start phases, not the rates. No timer or layout per frame.
struct LCHomeEditingTile: ViewModifier {
    @ObservedObject var flow: LCHomeReflow
    let id: String
    let editing: Bool
    let size: CGFloat
    var label = ""
    var minus: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scene
    @Environment(\.layoutDirection) private var direction
    @State private var swing = false
    @State private var bounce = false

    func body(content: Content) -> some View {
        let moving = editing && !reduceMotion && scene == .active
        let seed = UInt(bitPattern: id.hashValue)
        let sign: Double = seed & 1 == 0 ? 1 : -1
        let angle = moving ? sign * (swing ? 2.08 : -2.08) : 0
        let lift: CGFloat = seed & 2 == 0 ? 0.46 : -0.46
        let delta = flow.offsets[id] ?? .zero
        let diameter = max(18, min(24, size * 0.38))
        return content
            .overlay(alignment: .top) {
                if editing, let minus {
                    Button(action: minus) {
                        Image(systemName: "minus").font(.system(size: diameter * 0.55, weight: .bold))
                            .foregroundColor(.black).frame(width: diameter, height: diameter)
                            .background(Color(white: 0.81), in: Circle())
                            .frame(width: 38, height: 38).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .offset(x: (direction == .rightToLeft ? 1 : -1) * size * 0.445, y: size * 0.055 - 19)
                    .accessibilityLabel(label)
                    .accessibilityIdentifier("home.minus." + id)
                    .transition(.scale(scale: 0.35).combined(with: .opacity))
                }
            }
            .rotationEffect(.degrees(angle))
            .offset(y: moving ? (bounce ? lift : -lift) : 0)
            .opacity(flow.lifted == id || flow.grouping == id ? 0 : 1)
            .offset(delta)
            .onAppear { oscillate(moving, seed: seed) }
            .onChange(of: moving) { oscillate($0, seed: seed) }
    }

    private func oscillate(_ on: Bool, seed: UInt) {
        guard on else {
            swing = false
            bounce = false
            return
        }
        let rotation = Animation.easeInOut(duration: 0.128).repeatForever(autoreverses: true)
        let vertical = Animation.easeInOut(duration: 0.142).repeatForever(autoreverses: true)
        withAnimation(rotation.delay(Double((seed >> 2) % 16) * 0.008)) { swing = true }
        withAnimation(vertical.delay(Double((seed >> 6) % 16) * 0.009)) { bounce = true }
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
        var exited = false
        var sourcePage = 0
        var exitWork: DispatchWorkItem?

        init(site: LCHomeDragSite, control: LCHomeDragControl, window: UIWindow, start: CGPoint) {
            self.site = site
            self.control = control
            self.start = start
            let center = control.convert(CGPoint(x: control.bounds.midX, y: control.bounds.midY), to: window)
            let frame = CGRect(x: center.x - control.bounds.width / 2, y: center.y - control.bounds.height / 2,
                               width: control.bounds.width, height: control.bounds.height)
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
                    self.lifted.transform = CGAffineTransform(scaleX: 1.105, y: 1.105)
                }
            }
        }

        // Preview the first thumbnail inside the new folder while the
        // dragged app stays under the finger. No folder exists on disk yet.
        func previewFolder(over icon: LCHomeDragControl, frame: CGRect) -> UIView? {
            guard let window = lifted.superview else { return nil }
            let plate = UIView(frame: frame.insetBy(dx: -frame.width * 0.1, dy: -frame.height * 0.1))
            plate.backgroundColor = UIColor(white: 0.57, alpha: 0.43)
            plate.isUserInteractionEnabled = false
            plate.accessibilityElementsHidden = true
            plate.layer.cornerCurve = .continuous
            plate.layer.cornerRadius = plate.bounds.width * 0.224
            let image = UIImageView(image: icon.artwork())
            image.frame = frame.offsetBy(dx: -plate.frame.minX, dy: -plate.frame.minY)
            image.layer.cornerCurve = .continuous
            image.layer.cornerRadius = frame.width * 0.224
            image.clipsToBounds = true
            plate.addSubview(image)
            window.insertSubview(plate, belowSubview: lifted)
            let x = plate.bounds.width * (rtl ? 0.78 : 0.22)
            UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.17, delay: 0,
                           options: [.allowUserInteraction, .curveEaseOut]) {
                image.center = CGPoint(x: x, y: plate.bounds.height * 0.22)
                image.transform = CGAffineTransform(scaleX: 0.28, y: 0.28)
            }
            return plate
        }

        func finish(accepted: Bool, immediately: Bool = false, onLanding: (() -> Void)? = nil) {
            let view = lifted
            guard !immediately, !UIAccessibility.isReduceMotionEnabled else {
                onLanding?()
                view.removeFromSuperview()
                return
            }
            let scale: CGFloat = accepted && grouping ? 0.235 : 1
            let target = accepted ? (landing ?? view.center) : origin
            UIView.animate(withDuration: accepted ? 0.24 : 0.17, delay: 0,
                           usingSpringWithDamping: 0.89, initialSpringVelocity: 0,
                           options: [.beginFromCurrentState, .allowUserInteraction]) {
                view.center = target
                view.transform = CGAffineTransform(scaleX: scale, y: scale)
                if onLanding == nil { view.alpha = 0 }
            } completion: { _ in
                onLanding?()
                view.removeFromSuperview()
            }
        }
    }

    private struct Target {
        let action: LCHomeDrop
        let frame: CGRect
        var order: [String] = []
        var area: LCHomePageBounds?
    }

    fileprivate let pages = NSHashTable<LCHomePageBounds>.weakObjects()
    private let controls = NSHashTable<LCHomeDragControl>.weakObjects()
    let flow = LCHomeReflow()
    @Published private(set) var editing = false

    func setEditing(_ value: Bool) {
        guard value != editing else { return }
        if !value { cancel() }
        if value && active == nil { feedback.selectionChanged() }
        let animation: Animation? = UIAccessibility.isReduceMotionEnabled ? nil : .easeOut(duration: 0.16)
        withAnimation(animation) { editing = value }
    }

    func requestRemoval(_ id: String) {
        guard editing && !isDragging else { return }
        controls.allObjects.first { $0.isEnabled && $0.site?.id == id && $0.site?.zone == .grid }?.requestRemoval?()
    }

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
    private var active: Token?
    private weak var highlighted: UIView?
    private weak var folderPlate: UIView?
    private var preview: Target?
    private var groupWork: DispatchWorkItem?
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
    }

    func unregister(_ icon: LCHomeDragControl) {
        controls.remove(icon)
        if controls.count == 0 && active == nil { hold.view?.removeGestureRecognizer(hold) }
    }

    // The recognizer belongs to the window so a recycled page cannot cancel
    // the drag. It ignores every touch outside this launcher's own controls.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard gestureRecognizer === hold, active == nil else { return false }
        var view = touch.view
        while let current = view {
            if let icon = current as? LCHomeDragControl, icon.site?.owner === self, icon.isEnabled {
                hold.minimumPressDuration = editing ? 0.12 : 0.37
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
            if flow.lifted != nil { flow.lifted = nil }
            let token = Token(site: site, control: icon, window: window, start: start)
            token.sourcePage = pages.allObjects.first { area in
                area.zone == site.zone && area.slots?.ids.contains(site.id) == true
            }?.slots?.page ?? 0
            active = token
            feedback.selectionChanged()
            feedback.prepare()
        case .changed, .ended:
            guard let token = active else { return }
            let dx = point.x - token.start.x
            let dy = point.y - token.start.y
            if !token.moving && dx * dx + dy * dy >= (editing ? 25 : 81) {
                token.moving = true
                flow.lifted = token.site.id
                setEditing(true)
            }
            if token.moving {
                motion.moved(in: window, ending: gesture.state == .ended)
                token.lifted.center = CGPoint(x: token.origin.x + dx, y: token.origin.y + dy - 5)
                trackEdge(point, in: window, token: token)
                let target = target(for: token, at: point, in: window)
                if gesture.state == .ended {
                    if let target { remember(target, for: token) }
                    // Keep a single visible icon until its spring lands.
                    // An interrupted or newer drag takes precedence.
                    let settling = token.landing != nil && !token.grouping
                    reset(commit: target != nil, settling: settling)
                    if settling {
                        let id = token.site.id
                        token.finish(accepted: true) { [weak self] in
                            guard let self, self.active == nil, self.flow.lifted == id else { return }
                            self.flow.lifted = nil
                        }
                    } else {
                        token.finish(accepted: target != nil)
                    }
                    if let target { token.site.receive(token.site.id, target.action) }
                } else {
                    highlight(target)
                }
            } else if gesture.state == .ended {
                let icon = token.control
                reset()
                token.finish(accepted: false, immediately: true)
                if icon?.site?.id == token.site.id {
                    if !editing { icon?.showMenu() }
                    else if let folder = icon as? LCHomeFolderIcon { folder.reveal(editing: false) }
                }
            }
        case .cancelled, .failed: cancel()
        default: break
        }
    }

    private func trackEdge(_ point: CGPoint, in window: UIWindow, token: Token) {
        var rect = window.bounds
        if case .folder = token.site.zone, !token.exited {
            guard let page = pages.allObjects.first(where: { page in
                page.zone == token.site.zone && page.convert(page.bounds, to: window).contains(point)
            }) else { cancelTurn(); return }
            rect = page.convert(page.bounds, to: window)
        }
        let side = point.x < rect.minX + 22 ? -1 : (point.x > rect.maxX - 22 ? 1 : 0)
        guard side != edge else { return }
        cancelTurn()
        guard side != 0 else { return }
        edge = side
        let work = DispatchWorkItem { [weak self, weak token] in
            guard let self, let token, self.active === token, self.edge == side else { return }
            self.highlight(nil)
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

    private func reset(commit: Bool = false, settling: Bool = false) {
        cancelTurn()
        active?.exitWork?.cancel()
        clearGroup()
        preview = nil
        flow.shift([:], animated: !commit)
        if !settling { flow.lifted = nil }
        active = nil
        candidate = nil
        if controls.count == 0 { hold.view?.removeGestureRecognizer(hold) }
    }

    private func target(for token: Token, at point: CGPoint, in window: UIView) -> Target? {
        guard window.bounds.contains(point) else { return nil }
        let source = token.site
        var area: LCHomePageBounds?
        for page in pages.allObjects where page.window === window && page.slots != nil {
            if case .folder = source.zone, !token.exited {
                guard page.zone == source.zone else { continue }
            } else if case .folder = page.zone { continue }
            if page.convert(page.bounds, to: window).contains(point) { area = page; break }
        }
        if case .folder(let id) = source.zone, !token.exited {
            guard area != nil else {
                if token.exitWork == nil {
                    let work = DispatchWorkItem { [weak self, weak token] in
                        guard let self, let token, self.active === token, token.exitWork != nil else { return }
                        token.exited = true
                        self.highlight(nil)
                        self.cancelTurn()
                        token.site.leaveFolder()
                    }
                    token.exitWork = work
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: work)
                }
                return Target(action: .takeOut(id), frame: .zero)
            }
            token.exitWork?.cancel()
            token.exitWork = nil
        }
        guard let area, let slots = area.slots else {
            if token.exited, case .folder(let id) = source.zone {
                return Target(action: .takeOut(id), frame: .zero)
            }
            return nil
        }
        let rect = area.convert(area.bounds, to: window)
        let zone = area.zone
        let rtl = token.rtl
        let samePage = preview?.area === area
        let displayed = samePage ? (preview?.order ?? slots.ids) : slots.ids
        let earlier = source.zone == zone && token.sourcePage < slots.page
        let canInsert = area.acceptsNew || zone == source.zone

        func insert(_ target: String?, _ edge: LCHomeEdge) -> Target? {
            guard canInsert, target != source.id else { return nil }
            let order = slots.inserting(source.id, near: target, edge: edge, fromEarlierPage: earlier)
            guard let index = order.firstIndex(of: source.id) else { return nil }
            return Target(action: .move(zone, target, edge), frame: slots.frame(index, in: rect, rtl: rtl),
                          order: order, area: area)
        }

        // Resolve against settled cell centers, including the empty cell.
        // Never read a tile's presentation frame during its spring.
        let stride = max(1, (rect.width - 2 * slots.inset) / CGFloat(slots.columns))
        let x = rtl ? rect.maxX - point.x : point.x - rect.minX
        let col = min(slots.columns - 1, max(0, Int((x - slots.inset) / stride)))
        let y = point.y - rect.minY - slots.top - slots.side / 2
        let row = max(0, Int((y / max(1, slots.rowHeight)).rounded()))
        let i = row * slots.columns + col
        if i >= displayed.count {
            return insert(slots.ids.last(where: { $0 != source.id }), .after)
        }

        let id = displayed[i]
        let frame = slots.frame(i, in: rect, rtl: rtl)
        let dx = (point.x - frame.midX) * (rtl ? -1 : 1) / slots.side
        let dy = (point.y - frame.midY) / slots.side
        let fraction = 0.5 + dx
        // At an edge, address the original insertion boundary even if the
        // live hole has already moved under the finger. Otherwise approaching
        // a row end diagonally can leave the drop one position too early.
        if i < slots.ids.count, let edge = LCHomeSlots.boundary(fraction: fraction) {
            return insert(slots.ids[i], edge)
        }
        if id == source.id { return samePage ? preview : nil }
        let origin: LCHomeZone = token.exited ? .grid : source.zone
        guard let action = LCHomeDrop.resolve(source: source.id, from: origin, onto: id,
                                               in: zone, fraction: fraction) else { return nil }
        switch action {
        case .group where abs(dy) <= 0.30:
            // Keep the current vacancy while pausing over the visible icon.
            return Target(action: .group(id), frame: frame, order: displayed, area: area)
        case .move(_, _, let edge) where edge != .at:
            return insert(id, edge)
        default:
            if i < slots.ids.count {
                return insert(slots.ids[i], zone == source.zone ? .at : .before)
            }
            return insert(id, .after)
        }
    }

    private func remember(_ target: Target, for token: Token) {
        var frame = target.frame
        if case .group(let id) = target.action, let area = target.area, let slots = area.slots,
           let window = hold.view, let to = slots.ids.firstIndex(of: id) {
            let from = slots.ids.firstIndex(of: token.site.id)
            let shifts = from.map { $0 < to } ?? (area.zone == token.site.zone && token.sourcePage < slots.page)
            frame = slots.frame(max(0, to - (shifts ? 1 : 0)), in: area.convert(area.bounds, to: window), rtl: token.rtl)
            token.grouping = true
            token.landing = CGPoint(x: frame.midX, y: frame.minY + frame.height * 0.21)
        } else if !frame.isEmpty {
            token.landing = CGPoint(x: frame.midX, y: frame.midY)
        }
    }

    private func clearGroup() {
        groupWork?.cancel()
        groupWork = nil
        folderPlate?.removeFromSuperview()
        if flow.grouping != nil { flow.grouping = nil }
        highlighted?.layer.removeAnimation(forKey: "home.drop")
        highlighted = nil
        lastAction = nil
    }

    private func highlight(_ target: Target?) {
        guard target?.action != lastAction || (target == nil && preview != nil) else { return }
        clearGroup()
        guard let target, let token = active, let window = hold.view,
              let area = target.area, let slots = area.slots else {
            preview = nil
            flow.shift([:])
            return
        }
        lastAction = target.action
        switch target.action {
        case .group(let id):
            // Don't flash a folder or buzz for every icon crossed on the way.
            if preview?.area !== area { preview = nil; flow.shift([:]) }
            let work = DispatchWorkItem { [weak self, weak token] in
                guard let self, let token, self.active === token, self.lastAction == .group(id),
                      let view = self.controls.allObjects.first(where: { $0.site?.id == id }) else { return }
                self.feedback.selectionChanged()
                if !(view is LCHomeFolderIcon),
                   let plate = token.previewFolder(over: view, frame: target.frame) {
                    self.folderPlate = plate
                    self.flow.grouping = id
                    return
                }
                self.highlighted = view
                let reduced = UIAccessibility.isReduceMotionEnabled
                let pulse = CABasicAnimation(keyPath: reduced ? "opacity" : "transform.scale")
                pulse.fromValue = 1
                pulse.toValue = reduced ? 0.68 : 1.14
                pulse.duration = 0.14
                pulse.timingFunction = CAMediaTimingFunction(name: .easeOut)
                pulse.fillMode = .forwards
                pulse.isRemovedOnCompletion = false
                view.layer.add(pulse, forKey: "home.drop")
            }
            groupWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16, execute: work)
        case .move:
            let changed = preview?.order != target.order || preview?.area !== area
            preview = target
            if changed {
                let shifts = slots.offsets(for: target.order, source: token.site.id,
                                           in: area.convert(area.bounds, to: window), rtl: token.rtl)
                flow.shift(shifts)
            }
        case .takeOut: break
        }
    }
}
