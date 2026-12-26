// Local launcher moves only. UIKit tracks a single lifted image, including
// across pages. SwiftUI receives one edit on release, never per finger movement.
import SwiftUI
import UIKit

// Reuse existing launcher gesture callbacks and their actual window.
// Avoid both a second pan recognizer and a notification on every frame.
@MainActor
final class LCHomeMotion {
    private var nextSignal: TimeInterval = 0

    static func peak(in window: UIWindow?) -> Int {
        guard let window, let scene = window.windowScene else { return 0 }
        let process = ProcessInfo.processInfo
        return LCHomeCoast.peak(maximum: scene.screen.maximumFramesPerSecond,
            active: !window.isHidden && scene.activationState == .foregroundActive,
            lowPower: process.isLowPowerModeEnabled, hot: process.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue)
    }

    static func pace(_ animation: CAAnimation, in window: UIWindow?) {
        let rate = Float(peak(in: window))
        if rate > 60 {
            animation.preferredFrameRateRange = CAFrameRateRange(minimum: rate, maximum: rate, preferred: rate)
        }
    }

    func moved(in window: UIWindow?, ending: Bool = false) {
        guard #available(iOS 18.0, *), let window else { return }
        let now = CACurrentMediaTime()
        guard ending || now >= nextSignal else { return }
        nextSignal = now + 0.12
        NotificationCenter.default.post(name: Notification.Name("LCHomeInteractiveMotion"), object: window,
                                        userInfo: ending ? ["ending": true] : nil)
    }
}

struct LCHomeDragSite {
    let owner: LCHomeDrag
    let id: String
    let zone: LCHomeZone
    let lastMember: Bool
    let leaveFolder: () -> Void
    let turnPage: (Int) -> Void
    let receive: ([String], LCHomeDrop) -> String?
    var widget: LCHomeWidget? = nil
    var widgetPeers: [LCHomeWidget] = []
    var positionWidget: ((LCHomeWidget?, String?, Bool) -> Void)? = nil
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

    // Presenting a system menu while the finger is still down cancels the
    // window's long press. Show only its top level during that interval.
    // No action handlers, hit targets or accessibility nodes are duplicated.
    func heldMenu(in window: UIWindow, beside icon: CGRect) -> UIView? {
        guard let menu = actions?() else { return nil }
        let safe = window.bounds.inset(by: window.safeAreaInsets).insetBy(dx: 10, dy: 8)
        let width = min(safe.width, 262)
        let below = safe.maxY - icon.maxY - 12
        let above = icon.minY - safe.minY - 12
        let available = max(above, below)
        guard width >= 100, available >= 44 else { return nil }
        let panel = UIVisualEffectView(effect: UIAccessibility.isReduceTransparencyEnabled
            ? nil : UIBlurEffect(style: .systemMaterial))
        if panel.effect == nil { panel.backgroundColor = .secondarySystemBackground }
        panel.isUserInteractionEnabled = false
        panel.accessibilityElementsHidden = true
        panel.clipsToBounds = true
        panel.layer.cornerCurve = .continuous
        if #available(iOS 26, *) { panel.layer.cornerRadius = 24 }
        else { panel.layer.cornerRadius = 14 }
        let rtl = effectiveUserInterfaceLayoutDirection == .rightToLeft
        let font = UIFont.preferredFont(forTextStyle: .body)
        let height = max(44, ceil(font.lineHeight) + 18)
        var y: CGFloat = 0
        func append(_ item: UIMenuElement) {
            if let section = item as? UIMenu, section.options.contains(.displayInline) {
                if y > 0 { y += 6 }
                if #available(iOS 16, *), section.preferredElementSize == .small, !section.children.isEmpty {
                    let step = width / CGFloat(section.children.count)
                    for (index, child) in section.children.enumerated() {
                        let position = rtl ? section.children.count - index - 1 : index
                        let center = CGPoint(x: (CGFloat(position) + 0.5) * step, y: y + 26)
                        if (child as? UIAction)?.state == .on {
                            let selection = UIView(frame: CGRect(x: 0, y: 0, width: 38, height: 38))
                            selection.backgroundColor = .tertiarySystemFill
                            selection.layer.cornerRadius = 9
                            selection.center = center
                            panel.contentView.addSubview(selection)
                        }
                        let glyph = UIImageView(image: child.image)
                        glyph.tintColor = .label
                        glyph.bounds = CGRect(x: 0, y: 0, width: 22, height: 22)
                        glyph.center = center
                        glyph.contentMode = .scaleAspectFit
                        panel.contentView.addSubview(glyph)
                    }
                    y += 52
                    return
                }
                section.children.forEach(append)
                return
            }
            let action = item as? UIAction
            guard action?.attributes.contains(.hidden) != true, y < available else { return }
            let tint: UIColor = action?.attributes.contains(.disabled) == true ? .tertiaryLabel :
                (action?.attributes.contains(.destructive) == true ? .systemRed : .label)
            let image = item is UIMenu ? UIImage(systemName: "chevron.forward") : item.image
            let row = UILabel(frame: CGRect(x: rtl && image != nil ? 48 : 16, y: y,
                                            width: width - (image == nil ? 32 : 64), height: height))
            row.font = font
            row.text = item.title
            row.textColor = tint
            panel.contentView.addSubview(row)
            if let image {
                let glyph = UIImageView(image: image)
                glyph.frame = CGRect(x: rtl ? 15 : width - 37, y: y + (height - 22) / 2, width: 22, height: 22)
                glyph.tintColor = tint
                glyph.contentMode = .scaleAspectFit
                panel.contentView.addSubview(glyph)
            }
            if y > 0 {
                let rule = UIView(frame: CGRect(x: 0, y: y, width: width, height: 1 / window.screen.scale))
                rule.backgroundColor = .separator
                panel.contentView.addSubview(rule)
            }
            y += height
        }
        menu.children.forEach(append)
        guard y > 0 else { return nil }
        let h = min(y, available)
        let x = min(max(icon.midX - width / 2, safe.minX), safe.maxX - width)
        panel.frame = CGRect(x: x, y: below >= h ? icon.maxY + 12 : icon.minY - 12 - h,
                             width: width, height: h)
        return panel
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
    var widgetLayout: LCHomeLayout?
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
    var widgetLayout: LCHomeLayout? = nil
    func makeUIView(context: Context) -> LCHomePageBounds {
        let area = LCHomePageBounds(frame: .zero)
        area.owner = drag
        return area
    }
    func updateUIView(_ area: LCHomePageBounds, context: Context) {
        area.zone = zone
        area.slots = enabled ? slots : nil
        area.widgetLayout = widgetLayout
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
    @Published var landingFolder: String?
    @Published var extracted: String?
    @Published var stacked = Set<String>()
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

// Only the decorative glass rim is drawn by SwiftUI during landing.
struct LCHomeLandingRim: ViewModifier {
    @ObservedObject var flow: LCHomeReflow
    let id: String
    func body(content: Content) -> some View {
        content.opacity(flow.landingFolder == id ? 0 : 1)
    }
}

// Move the complete tile, including the caption and badge. The reference
// rocks ~2 degrees at 3.91 Hz with a separate 3.52 Hz vertical drift.
// Only the visual transform samples the animation timeline. Keep the same
// control and view identity when the finger starts a drag or taps Done.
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

    func body(content: Content) -> some View {
        let hidden = flow.lifted == id || flow.grouping == id || flow.stacked.contains(id)
        let moving = editing && !hidden && !reduceMotion && scene == .active
        let seed = UInt(bitPattern: id.hashValue)
        let delta = flow.offsets[id] ?? .zero
        let diameter = max(18, min(24, size * 0.38))
        let tile = content
            .overlay(alignment: .top) {
                if editing, !hidden, let minus {
                    Button(action: minus) {
                        Image(systemName: "minus").font(.system(size: diameter * 0.55, weight: .bold))
                            .foregroundColor(.black).frame(width: diameter, height: diameter)
                            .background(Color(white: 0.81), in: Circle())
                            .frame(width: 38, height: 38).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .allowsHitTesting(flow.lifted == nil)
                    .offset(x: (direction == .rightToLeft ? 1 : -1) * (size / 2 - min(8, size * 0.055)),
                            y: min(8, size * 0.055) - 19)
                    .accessibilityLabel(label)
                    .accessibilityIdentifier("home.minus." + id)
                    .transition(.scale(scale: 0.35).combined(with: .opacity))
                }
            }
        return TimelineView(.animation(paused: !moving)) { context in
            let rock = LCHomeRock(moving: moving, seed: seed, time: context.date.timeIntervalSinceReferenceDate)
            tile.rotationEffect(.degrees(rock.degrees * (size > 100 ? 0.42 : 1)))
                .offset(y: rock.rise)
        }
        .opacity(hidden ? 0 : 1)
        .offset(delta)
    }
}

@MainActor
final class LCHomeDrag: NSObject, ObservableObject, UIGestureRecognizerDelegate {
    var folderTint = UIColor(white: 0.55, alpha: 1)
    @MainActor private final class Token {
        let site: LCHomeDragSite
        let lifted: UIView
        weak var control: LCHomeDragControl?
        let origin: CGPoint
        let start: CGPoint
        let rtl: Bool
        var moving = false
        var landing: CGPoint?
        var exited = false
        var sourcePage = 0
        var proposed: LCHomeWidget?
        var widgetTarget: String?
        var stacking: String?
        var stackWork: DispatchWorkItem?
        var extra = [String]()
        var ids: [String] { [site.id] + extra }
        private let badge = UILabel()
        private var cards = [UIImageView]()
        // The visible fan is capped at five layers. Keep the remaining
        // small thumbnails for the individual flights on release.
        private var artwork = [UIImage]()
        private var lastPoint: CGPoint?
        private var collapse: DispatchWorkItem?
        private var fan = CGSize.zero

        func append(_ icon: LCHomeIcon, id: String) {
            extra.append(id)
            artwork.append(icon.artwork())
            let thumb = UIImageView(image: artwork.last)
            thumb.bounds = lifted.bounds
            thumb.center = icon.convert(CGPoint(x: icon.bounds.midX, y: icon.bounds.midY), to: lifted)
            thumb.layer.cornerCurve = .continuous
            thumb.layer.cornerRadius = lifted.bounds.width * 0.224
            thumb.clipsToBounds = true
            lifted.addSubview(thumb)
            cards.append(thumb)
            // Bound the artwork, retaining the most recent card on top.
            if cards.count > 5 { cards.removeFirst().removeFromSuperview() }
            let diameter: CGFloat = ids.count >= 100 ? 27 : 21
            badge.font = .monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
            badge.backgroundColor = .systemBlue
            badge.textAlignment = .center
            badge.textColor = .white
            badge.text = String(ids.count)
            badge.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
            badge.center = CGPoint(x: rtl ? 0 : lifted.bounds.width, y: 0)
            badge.layer.cornerRadius = diameter / 2
            badge.clipsToBounds = true
            lifted.addSubview(badge)
            let reduced = UIAccessibility.isReduceMotionEnabled
            if !reduced { badge.transform = CGAffineTransform(scaleX: 0.7, y: 0.7) }
            lastPoint = lifted.center
            arrange(.zero, duration: reduced ? 0 : 0.24)
        }

        private func arrange(_ spread: CGSize, duration: TimeInterval) {
            fan = spread
            let center = CGPoint(x: lifted.bounds.midX, y: lifted.bounds.midY)
            let layers = Array(cards.reversed())
            let count = CGFloat(max(1, layers.count - 1))
            UIView.animate(withDuration: duration, delay: 0, usingSpringWithDamping: 0.86,
                           initialSpringVelocity: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
                for (i, card) in layers.enumerated() {
                    let distance = CGFloat(i) / count
                    card.center = CGPoint(x: center.x + spread.width * distance,
                                          y: center.y + spread.height * distance + min(5, CGFloat(i) * 2))
                    card.transform = i == 0 ? .identity :
                        CGAffineTransform(rotationAngle: i % 2 == 0 ? -0.07 : 0.068)
                }
                self.badge.transform = .identity
            }
        }

        // A stack trails the moving finger in either axis, then closes
        // back up. Only the top card participates in drop hit testing.
        func trail() {
            guard cards.count > 1, !UIAccessibility.isReduceMotionEnabled, let previous = lastPoint else { return }
            let point = lifted.center
            let dx = previous.x - point.x, dy = previous.y - point.y
            let distance = hypot(dx, dy)
            guard distance >= 4 else { return }
            lastPoint = point
            let length = min(lifted.bounds.width * min(1.13, CGFloat(cards.count - 1) * 0.29), distance * 3.8)
            let next = CGSize(width: fan.width * 0.45 + length * dx / distance * 0.55,
                              height: fan.height * 0.45 + length * dy / distance * 0.55)
            arrange(next, duration: 0.135)
            collapse?.cancel()
            let work = DispatchWorkItem { [weak self] in self?.arrange(.zero, duration: 0.23) }
            collapse = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.095, execute: work)
        }

        private func settleStack() {
            collapse?.cancel()
            guard cards.count > 1 else { return }
            badge.isHidden = true
            arrange(.zero, duration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.13)
        }

        var exitWork: DispatchWorkItem?
        var foldWork: DispatchWorkItem?
        private var emphasis: UIVisualEffectView?
        private var dwell: DispatchWorkItem?
        private var menuPreview: UIView?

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
            artwork.append(control.artwork())
            let image = UIImageView(image: artwork.last)
            image.frame = lifted.bounds
            image.contentMode = .scaleAspectFill
            image.layer.cornerCurve = .continuous
            image.layer.cornerRadius = site.widget == nil ? frame.width * 0.224 : min(frame.width, frame.height) * LCHomeWidget.corner
            image.clipsToBounds = true
            if let widget = site.widget, !widget.face.isCalendar {
                let live = LCHomeWidgetControl(frame: image.bounds)
                live.isUserInteractionEnabled = false
                live.accessibilityElementsHidden = true
                live.update(widget.face, city: widget.cityIdentifier, live: true)
                image.addSubview(live)
            }
            lifted.addSubview(image)
            cards.append(image)
            lifted.layer.shadowPath = UIBezierPath(roundedRect: image.bounds, cornerRadius: image.layer.cornerRadius).cgPath
            lifted.layer.shadowOpacity = 0.27
            lifted.layer.shadowOffset = CGSize(width: 0, height: 5)
            lifted.layer.shadowRadius = 9
            window.addSubview(lifted)
            // A direct drag should never flash a full-screen menu blur.
            if !site.owner.editing {
                let work = DispatchWorkItem { [weak self, weak window] in
                    guard let self, let window, !self.moving, self.lifted.superview === window,
                          self.control?.site?.id == self.site.id else { return }
                    if !UIAccessibility.isReduceTransparencyEnabled && !UIAccessibility.isReduceMotionEnabled {
                        let backdrop = UIVisualEffectView(effect: nil)
                        backdrop.frame = window.bounds
                        backdrop.isUserInteractionEnabled = false
                        backdrop.accessibilityElementsHidden = true
                        window.insertSubview(backdrop, belowSubview: self.lifted)
                        self.emphasis = backdrop
                        UIView.animate(withDuration: 0.183, delay: 0, options: .allowUserInteraction) {
                            backdrop.effect = UIBlurEffect(style: .systemUltraThinMaterial)
                        }
                    }
                    guard let panel = self.control?.heldMenu(in: window, beside: frame) else { return }
                    window.insertSubview(panel, belowSubview: self.lifted)
                    self.menuPreview = panel
                    if !UIAccessibility.isReduceMotionEnabled {
                        panel.alpha = 0
                        panel.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
                        UIView.animate(withDuration: 0.183, delay: 0, options: [.allowUserInteraction, .curveEaseOut]) {
                            panel.alpha = 1
                            panel.transform = .identity
                        }
                    }
                }
                dwell = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.355, execute: work)
            }
            if !UIAccessibility.isReduceMotionEnabled {
                UIView.animate(withDuration: 0.14, delay: 0, options: [.allowUserInteraction, .curveEaseOut]) {
                    let scale: CGFloat = site.widget == nil ? 1.10 : 1.075
                    self.lifted.transform = CGAffineTransform(scaleX: scale, y: scale)
                }
            }
        }

        func removeEmphasis(immediate: Bool = false) {
            dwell?.cancel()
            dwell = nil
            let panel = menuPreview
            let backdrop = emphasis
            guard panel != nil || backdrop != nil else { return }
            menuPreview = nil
            emphasis = nil
            if immediate || UIAccessibility.isReduceMotionEnabled {
                panel?.removeFromSuperview()
                backdrop?.removeFromSuperview()
            } else {
                // The icon follows the finger immediately. Let the menu and
                // the blur recede together, even if the lift was interrupted.
                UIView.animate(withDuration: 0.16, delay: 0,
                               options: [.allowUserInteraction, .beginFromCurrentState, .curveEaseOut]) {
                    panel?.alpha = 0
                    panel?.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
                    backdrop?.effect = nil
                } completion: { _ in
                    panel?.removeFromSuperview()
                    backdrop?.removeFromSuperview()
                }
            }
        }

        // Keep this plate alive across the model commit. The live folder is
        // hidden until both the original and the lifted icon have landed.
        func previewFolder(over icon: LCHomeDragControl, frame: CGRect) -> UIView? {
            guard let window = lifted.superview else { return nil }
            let existing = icon as? LCHomeFolderIcon
            let plate = UIView(frame: frame)
            plate.isUserInteractionEnabled = false
            plate.accessibilityElementsHidden = true
            plate.layer.cornerCurve = .continuous
            plate.layer.cornerRadius = frame.width * 0.224
            if existing == nil {
                plate.backgroundColor = site.owner.folderTint
            }
            let image = UIImageView(image: icon.artwork())
            image.frame = plate.bounds
            image.layer.cornerCurve = .continuous
            image.layer.cornerRadius = frame.width * 0.224
            image.clipsToBounds = true
            plate.addSubview(image)
            window.insertSubview(plate, belowSubview: lifted)
            // First acknowledge the collision without immediately eating
            // the target. A sustained hover or the actual release folds it.
            let reduced = UIAccessibility.isReduceMotionEnabled
            UIView.animate(withDuration: reduced ? 0 : 0.12, delay: 0,
                           options: [.allowUserInteraction, .curveEaseOut]) {
                if existing == nil {
                    image.alpha = 0.6
                    image.transform = CGAffineTransform(scaleX: 0.74, y: 0.74)
                }
                if !reduced { plate.transform = CGAffineTransform(scaleX: 1.21, y: 1.21) }
            }
            if existing == nil && !reduced {
                let work = DispatchWorkItem { [weak self, weak plate] in
                    guard let self, let plate, plate.superview != nil else { return }
                    self.foldTarget(in: plate)
                }
                foldWork = work
                DispatchQueue.main.asyncAfter(deadline: .now() + LCHomeFolderMotion.fold, execute: work)
            }
            return plate
        }

        private func foldTarget(in plate: UIView) {
            guard let image = plate.subviews.first else { return }
            let first = LCHomeFolderMotion.thumbnail(0, in: plate.bounds, rtl: rtl)
            let scale = first.width / max(1, image.bounds.width)
            UIView.animate(withDuration: 0.19, delay: 0,
                           options: [.allowUserInteraction, .beginFromCurrentState, .curveEaseOut]) {
                image.alpha = 1
                image.center = CGPoint(x: first.midX, y: first.midY)
                image.transform = CGAffineTransform(scaleX: scale, y: scale)
            }
        }

        func land(in plate: UIView, frame: CGRect, slot: Int, newFolder: Bool, onLanding: @escaping () -> Void) {
            settleStack()
            let cell = LCHomeFolderMotion.thumbnail(slot, in: frame, rtl: rtl)
            let scale = cell.width / max(1, lifted.bounds.width)
            let image = lifted
            if newFolder { foldTarget(in: plate) }
            // The plate and the gap close slightly ahead of the lifted app.
            UIView.animate(withDuration: 0.24, delay: 0, usingSpringWithDamping: 0.92, initialSpringVelocity: 0,
                           options: [.allowUserInteraction, .beginFromCurrentState]) {
                plate.transform = .identity
                plate.center = CGPoint(x: frame.midX, y: frame.midY)
            }
            UIView.animate(withDuration: LCHomeFolderMotion.landing, delay: 0.018,
                           options: [.allowUserInteraction, .beginFromCurrentState, .curveEaseInOut]) {
                image.center = CGPoint(x: cell.midX, y: cell.midY)
                image.transform = CGAffineTransform(scaleX: scale, y: scale)
                image.layer.shadowOpacity = 0
                if slot >= 9 { image.alpha = 0 }
            } completion: { _ in
                onLanding()
                image.removeFromSuperview()
                plate.removeFromSuperview()
            }
        }

        func separate(in overlay: UIView) -> [UIImageView] {
            collapse?.cancel()
            removeEmphasis(immediate: true)
            let parent = lifted.layer.presentation() ?? lifted.layer
            let fallback = lifted.convert(lifted.bounds, to: overlay)
            return artwork.enumerated().map { index, image in
                let view = UIImageView(image: image)
                let cardIndex = index - (artwork.count - cards.count)
                var start = fallback
                if cards.indices.contains(cardIndex) {
                    let card = cards[cardIndex]
                    let p = card.layer.presentation()?.position ?? card.center
                    start.origin.x += (p.x - parent.bounds.midX) * fallback.width / max(parent.bounds.width, 1)
                    start.origin.y += (p.y - parent.bounds.midY) * fallback.height / max(parent.bounds.height, 1)
                }
                view.frame = start
                view.layer.cornerCurve = .continuous
                view.layer.cornerRadius = start.width * 0.224
                view.clipsToBounds = true
                overlay.addSubview(view)
                return view
            }
        }

        func finish(accepted: Bool, immediately: Bool = false, onLanding: (() -> Void)? = nil) {
            settleStack()
            removeEmphasis(immediate: immediately)
            let view = lifted
            guard !immediately, !UIAccessibility.isReduceMotionEnabled else {
                onLanding?()
                view.removeFromSuperview()
                return
            }
            let target = accepted ? (landing ?? view.center) : origin
            UIView.animate(withDuration: accepted ? (site.widget == nil ? 0.26 : 0.35) : 0.19, delay: 0,
                           usingSpringWithDamping: 0.89, initialSpringVelocity: 0,
                           options: [.beginFromCurrentState, .allowUserInteraction]) {
                view.center = target
                view.alpha = 1
                view.transform = .identity
                view.layer.shadowOpacity = 0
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
    var editedFolders = Set<String>()

    func setEditing(_ value: Bool) {
        guard value != editing else { return }
        if !value { cancel(); editedFolders.removeAll() }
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
    private weak var folderPlate: UIView?
    private var preview: Target?
    private var groupWork: DispatchWorkItem?
    private var vacancyWork: DispatchWorkItem?
    private var vacancySince: TimeInterval?
    private weak var stackOverlay: UIView?
    private weak var landingPlate: UIView?
    private weak var landingImage: UIView?
    private var lastAction: LCHomeDrop?
    private var edge = 0
    private var turn: DispatchWorkItem?
    var isDragging: Bool { active != nil }

    func startsInStack(_ point: CGPoint) -> Bool {
        controls.allObjects.contains { control in
            guard (control.site?.widget?.count ?? 0) > 1, let window = control.window else { return false }
            return control.convert(control.bounds, to: window).contains(point)
        }
    }
    private let motion = LCHomeMotion()

    func pageMoved(ending: Bool = false) {
        motion.moved(in: hold.view as? UIWindow, ending: ending)
    }

    func register(_ icon: LCHomeDragControl) {
        controls.add(icon)
        if let folder = icon as? LCHomeFolderIcon {
            folder.coverArtwork(flow.landingFolder != nil && folder.site?.id == flow.landingFolder)
        }
        if let window = icon.window, hold.view !== window { window.addGestureRecognizer(hold) }
    }

    func unregister(_ icon: LCHomeDragControl) {
        controls.remove(icon)
        if controls.count == 0 && active == nil { hold.view?.removeGestureRecognizer(hold) }
    }

    // The recognizer belongs to the window so a recycled page cannot cancel
    // the drag. It ignores every touch outside this launcher's own controls.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard gestureRecognizer === hold else { return false }
        var view = touch.view
        while let current = view {
            if let icon = current as? LCHomeDragControl, icon.site?.owner === self, icon.isEnabled {
                if let token = active {
                    if let app = icon as? LCHomeIcon { collect(app, whileDragging: token) }
                    return false
                }
                hold.minimumPressDuration = editing ? 0.12 : 0.37
                candidate = icon
                start = touch.location(in: hold.view)
                return true
            }
            view = current.superview
        }
        return false
    }

    private func collect(_ icon: LCHomeIcon, whileDragging token: Token) {
        guard token.moving, !token.exited, token.site.widget == nil,
              !token.site.id.hasPrefix("folder/"), token.site.zone != .dock,
              let site = icon.site, site.zone == token.site.zone, !token.ids.contains(site.id) else { return }
        token.append(icon, id: site.id)
        flow.stacked.insert(site.id)
        feedback.selectionChanged()
        clearGroup()
        preview = nil
        if let window = icon.window, let area = pages.allObjects.first(where: {
            $0.window === window && $0.zone == site.zone && $0.slots?.ids.contains(site.id) == true
        }), let slots = area.slots {
            let remaining = slots.ids.filter { !token.ids.contains($0) }
            let offsets = slots.offsets(for: remaining, source: token.site.id,
                                        in: area.convert(area.bounds, to: window), rtl: token.rtl)
            flow.shift(offsets)
        }
        refreshTarget(after: 0.04, token: token)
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
            stopLanding()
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
                if !UIAccessibility.isReduceTransparencyEnabled {
                    UIView.animate(withDuration: 0.11) { token.lifted.alpha = token.site.widget == nil ? 0.965 : 1 }
                }
                token.removeEmphasis()
                flow.lifted = token.site.id
                setEditing(true)
            }
            if token.moving {
                motion.moved(in: window, ending: gesture.state == .ended)
                token.lifted.center = LCHomeFolderMotion.center(origin: token.origin, start: token.start, touch: point)
                if gesture.state == .changed { token.trail() }
                trackEdge(point, in: window, token: token)
                if token.site.widget != nil {
                    positionWidget(token, in: window, commit: gesture.state == .ended)
                    return
                }
                let target = target(for: token, at: token.lifted.center, in: window)
                if gesture.state == .ended {
                    if let target, case .group(let id) = target.action,
                       settleGroup(id, target: target, token: token, window: window) { return }
                    if let target, !target.frame.isEmpty {
                        token.landing = CGPoint(x: target.frame.midX, y: target.frame.midY)
                    }
                    if !token.extra.isEmpty && !UIAccessibility.isReduceMotionEnabled {
                        settleStack(token, target: target, window: window)
                        return
                    }
                    // Keep a single visible icon until its spring lands.
                    // An interrupted or newer drag takes precedence.
                    let settling = token.landing != nil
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
                    if let target { _ = token.site.receive(token.ids, target.action) }
                } else {
                    highlight(target)
                }
            } else if gesture.state == .ended {
                let icon = token.control
                reset()
                token.finish(accepted: false, immediately: true)
                if icon?.site?.id == token.site.id {
                    if !editing || token.site.widget != nil { icon?.showMenu() }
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
            self.refreshTarget(after: 0.26, token: token)
        }
        turn = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.48, execute: work)
    }

    // A page or folder may move beneath a completely stationary touch.
    private func refreshTarget(after delay: TimeInterval, token: Token) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self, weak token] in
            guard let self, let token, self.active === token, let window = self.hold.view else { return }
            if token.site.widget != nil {
                self.positionWidget(token, in: window, commit: false)
                return
            }
            self.highlight(self.target(for: token, at: token.lifted.center, in: window))
        }
    }

    private func cancelTurn() {
        turn?.cancel()
        turn = nil
        edge = 0
    }

    // SwiftUI can commit its next opacity update a frame after UIKit has
    // removed the temporary plate. Swap both faces on the main thread now.
    // A folder mounted later reads the same state in updateUIView.
    private func setLandingFolder(_ id: String?) {
        flow.landingFolder = id
        for case let folder as LCHomeFolderIcon in controls.allObjects {
            folder.coverArtwork(id != nil && folder.site?.id == id)
        }
    }

    private func stopLanding() {
        if let overlay = stackOverlay {
            stackOverlay = nil
            overlay.removeFromSuperview()
            flow.stacked = []
            flow.lifted = nil
            flow.shift([:], animated: false)
        }
        guard landingPlate != nil else { return }
        setLandingFolder(nil)
        landingPlate?.removeFromSuperview()
        landingImage?.removeFromSuperview()
        landingPlate = nil
        landingImage = nil
        flow.shift([:], animated: false)
    }

    func cancel() {
        stopLanding()
        if active?.proposed != nil { active?.site.positionWidget?(nil, nil, false) }
        active?.finish(accepted: false, immediately: true)
        reset()
    }

    // Both the gallery and placed widgets use the same window gesture.
    // Repack only at cell boundaries. Never pass a widget to app grouping.
    private func positionWidget(_ token: Token, in window: UIView, commit: Bool) {
        guard let widget = token.site.widget else { return }
        let center = token.lifted.center
        if let page = pages.allObjects.first(where: { area in
            guard area.window === window, area.zone == .grid, area.widgetLayout != nil else { return false }
            let rect = area.convert(area.bounds, to: window)
            return rect.minX <= window.bounds.midX && rect.maxX > window.bounds.midX
        }), let slots = page.slots, let layout = page.widgetLayout {
            let rect = page.convert(page.bounds, to: window)
            let next = LCHomeWidgetGrid.snap(widget, center: center, in: rect, layout: layout,
                                            margin: slots.inset, top: slots.top, page: slots.page, rtl: token.rtl,
                                            previous: token.proposed)
            let (w,h) = LCHomeWidgetGrid.span(widget.size, in: layout)
            let spot = LCHomeWidgetGrid.Spot(page: next.page, row: next.row, column: next.column, width: w, height: h)
            let target = spot.frame(in: rect, layout: layout, margin: slots.inset, top: slots.top, rtl: token.rtl)
            token.landing = CGPoint(x: target.midX, y: target.midY)
            // Measure against the pre-drag layout. A displaced neighbour's
            // temporary position must never become the next stack target.
            let peer = token.site.widgetPeers.first { $0.accepts(next) }
            let candidate = spot.centered(center, in: target, retaining: token.widgetTarget != nil) ? peer?.id : nil
            let changed = next != token.proposed || candidate != token.widgetTarget
            token.proposed = next
            if candidate != token.widgetTarget {
                token.stackWork?.cancel()
                token.stackWork = nil
                token.stacking = nil
                token.widgetTarget = candidate
                if let candidate, !commit {
                    let wait = DispatchWorkItem { [weak self, weak token] in
                        guard let self, let token, self.active === token,
                              token.widgetTarget == candidate else { return }
                        token.stacking = candidate
                        token.site.positionWidget?(token.proposed, candidate, false)
                        self.feedback.selectionChanged()
                    }
                    token.stackWork = wait
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.16, execute: wait)
                }
            }
            if changed && !commit { token.site.positionWidget?(next, token.stacking, false) }
        }
        guard commit else { return }
        let proposal = token.proposed
        reset(commit: proposal != nil, settling: proposal != nil)
        token.site.positionWidget?(proposal, token.stacking, true)
        token.finish(accepted: proposal != nil) { [weak self] in
            guard let self, self.active == nil, self.flow.lifted == widget.id else { return }
            self.flow.lifted = nil
        }
    }

    private func reset(commit: Bool = false, settling: Bool = false, keepStack: Bool = false) {
        cancelTurn()
        active?.exitWork?.cancel()
        active?.stackWork?.cancel()
        if flow.extracted != nil { flow.extracted = nil }
        if !keepStack && !flow.stacked.isEmpty { flow.stacked = [] }
        clearGroup()
        preview = nil
        flow.shift([:], animated: !commit)
        if !settling { flow.lifted = nil }
        active = nil
        candidate = nil
        if controls.count == 0 { hold.view?.removeGestureRecognizer(hold) }
    }

    private func target(for token: Token, at point: CGPoint, in window: UIView) -> Target? {
        let source = token.site
        // Off the grid an extracted icon returns to the slot beside its
        // folder (or replaces an empty folder). Never fade out a second copy.
        func extraction(_ folder: String) -> Target {
            if let area = pages.allObjects.first(where: {
                $0.window === window && $0.zone == .grid && $0.slots?.ids.contains(folder) == true
            }), let slots = area.slots, let index = slots.ids.firstIndex(of: folder) {
                var ids = slots.ids
                let landing = index + (source.lastMember ? 0 : 1)
                if source.lastMember { ids.remove(at: index) }
                ids.insert(source.id, at: landing)
                let rect = area.convert(area.bounds, to: window)
                return Target(action: .takeOut(folder), frame: slots.frame(landing, in: rect, rtl: token.rtl),
                              order: ids, area: area)
            }
            return Target(action: .takeOut(folder), frame: .zero)
        }
        func outside() -> Target? {
            if let preview, let area = preview.area, area.window === window,
               area.convert(area.bounds, to: window).contains(CGPoint(x: preview.frame.midX, y: preview.frame.midY)) {
                return preview
            }
            if case .folder(let id) = source.zone { return extraction(id) }
            return nil
        }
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
                        self.flow.extracted = token.site.id
                        token.site.leaveFolder()
                        self.refreshTarget(after: 0.20, token: token)
                    }
                    token.exitWork = work
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.20, execute: work)
                }
                return extraction(id)
            }
            token.exitWork?.cancel()
            token.exitWork = nil
        }
        guard let area, let slots = area.slots else { return outside() }
        let rect = area.convert(area.bounds, to: window)
        let zone = area.zone
        if zone == .dock && !token.extra.isEmpty { return nil }
        let rtl = token.rtl
        let samePage = preview?.area === area
        let available = token.extra.isEmpty ? slots.ids : slots.ids.filter { !token.ids.contains($0) }
        let displayed = samePage ? (preview?.order ?? available) : available
        let earlier = source.zone == zone && token.sourcePage < slots.page
        let canInsert = area.acceptsNew || zone == source.zone

        func insert(_ target: String?, _ edge: LCHomeEdge) -> Target? {
            guard canInsert else { return outside() }
            let order: [String]
            if token.extra.isEmpty {
                order = slots.inserting(source.id, near: target, edge: edge, fromEarlierPage: earlier)
            } else {
                // Compact selected apps immediately. Reserve one gap while
                // carrying a stack and commit the complete set atomically.
                order = LCHomePlacement.inserting(source.id, into: available, near: target, edge: edge)
            }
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
        let cell = row * slots.columns + col
        if let free = slots.freeCells, !free.contains(cell), cell < (free.last ?? Int.max) {
            return samePage ? preview : nil
        }
        let i = slots.freeCells.map { $0.firstIndex(of: cell) ?? $0.count } ?? cell
        if i >= displayed.count {
            return insert(available.last(where: { $0 != source.id }), .after)
        }

        let id = displayed[i]
        if token.extra.contains(id) { return nil }
        let frame = slots.frame(i, in: rect, rtl: rtl)
        let dx = (point.x - frame.midX) * (rtl ? -1 : 1) / slots.side
        let dy = (point.y - frame.midY) / slots.side
        let fraction = 0.5 + dx
        // Hit-test the displayed icon before the insertion boundary. The
        // source can already be in another row after a previous vacancy.
        let origin: LCHomeZone = token.exited ? .grid : source.zone
        let action = LCHomeDrop.resolve(source: source.id, from: origin, onto: id,
            in: zone, fraction: fraction, dy: dy, hovering: flow.grouping == id)
        if case .group? = action {
            return Target(action: .group(id), frame: frame, order: displayed, area: area)
        }
        if !token.extra.isEmpty, id == source.id { return preview }
        if i < available.count, let edge = LCHomeSlots.boundary(fraction: fraction) {
            return insert(token.extra.isEmpty ? available[i] : id, edge)
        }
        if id == source.id { return samePage ? preview : insert(id, .at) }
        guard let action else { return nil }
        switch action {
        case .move(_, _, let edge) where edge != .at:
            return insert(id, edge)
        default:
            if i < available.count {
                return insert(token.extra.isEmpty ? available[i] : id, zone == source.zone ? .at : .before)
            }
            return insert(id, .after)
        }
    }

    private func beginGroup(_ id: String, on icon: LCHomeDragControl, target: Target, token: Token) {
        guard flow.grouping != id || folderPlate == nil else { return }
        guard let plate = token.previewFolder(over: icon, frame: target.frame) else { return }
        feedback.selectionChanged()
        folderPlate = plate
        flow.grouping = id
    }

    // A stack can wrap around widgets, cross a row or span pages. Resolve
    // destinations from the committed grid, never from the one-gap preview.
    private func settleStack(_ token: Token, target: Target?, window: UIWindow) {
        let overlay = UIView(frame: window.bounds)
        overlay.isUserInteractionEnabled = false
        overlay.accessibilityElementsHidden = true
        window.addSubview(overlay)
        stackOverlay = overlay
        let images = token.separate(in: overlay)
        let ids = token.ids
        let rtl = token.rtl
        let fallback = target?.frame
        let zone = target?.area?.zone ?? token.site.zone
        var origins = [String: CGPoint]()
        if let area = target?.area, let slots = area.slots {
            let rect = area.convert(area.bounds, to: overlay)
            for (i, id) in (slots.ids + slots.suffix).enumerated() where !ids.contains(id) {
                let frame = slots.frame(i, in: rect, rtl: rtl)
                let offset = flow.offsets[id] ?? .zero
                origins[id] = CGPoint(x: frame.midX + offset.width, y: frame.midY + offset.height)
            }
        }
        reset(commit: true, settling: true, keepStack: true)
        if let target { _ = token.site.receive(ids, target.action) }
        token.lifted.removeFromSuperview()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.022) { [weak self, weak overlay] in
            guard let self, let overlay, self.stackOverlay === overlay else {
                overlay?.removeFromSuperview()
                return
            }
            var frames = [String: CGRect]()
            for area in self.pages.allObjects where area.window === overlay.window && area.zone == zone {
                guard let slots = area.slots else { continue }
                let rect = area.convert(area.bounds, to: overlay)
                for (i, id) in (slots.ids + slots.suffix).enumerated() {
                    let frame = slots.frame(i, in: rect, rtl: rtl)
                    if frames[id] == nil || frame.intersects(overlay.bounds) { frames[id] = frame }
                }
            }
            var shifts = [String: CGSize]()
            for (id, point) in origins {
                guard let frame = frames[id], frame.intersects(overlay.bounds) else { continue }
                shifts[id] = CGSize(width: point.x - frame.midX, height: point.y - frame.midY)
            }
            self.flow.shift(shifts, animated: false)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.016) { [weak self, weak overlay] in
                guard let self, let overlay, self.stackOverlay === overlay else { return }
                self.flow.shift([:])
            }
            let duration = 0.32
            let stagger = 0.011
            for (index, image) in images.enumerated() {
                let end = frames[ids[index]]
                let delay = Double(min(8, index)) * stagger
                UIView.animate(withDuration: duration, delay: delay, usingSpringWithDamping: 0.87,
                               initialSpringVelocity: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
                    if let frame = end ?? fallback, !frame.isEmpty {
                        image.frame = frame
                        image.layer.cornerRadius = frame.width * 0.224
                    }
                    if end == nil { image.alpha = 0 }
                } completion: { [weak self, weak overlay] _ in
                    guard index == images.count - 1 else { return }
                    defer { overlay?.removeFromSuperview() }
                    guard let self, let overlay, self.stackOverlay === overlay else { return }
                    self.stackOverlay = nil
                    self.flow.lifted = nil
                    self.flow.stacked = []
                }
            }
        }
    }

    private func settleGroup(_ id: String, target: Target, token: Token, window: UIWindow) -> Bool {
        guard let area = target.area, let slots = area.slots, let to = slots.ids.firstIndex(of: id),
              let icon = controls.allObjects.first(where: { $0.site?.id == id && $0.window === window }) else { return false }
        let source = token.site.id
        let slot = (icon as? LCHomeFolderIcon)?.memberCount ?? 1
        let earlier = area.zone == token.site.zone && token.sourcePage < slots.page
        let removed = slots.ids.prefix(to).filter { token.ids.contains($0) }.count
        let shifts = removed + (earlier && !slots.ids.contains(source) ? 1 : 0)
        let rect = area.convert(area.bounds, to: window)
        let frame = slots.frame(max(0, to - shifts), in: rect, rtl: token.rtl)
        let reduced = UIAccessibility.isReduceMotionEnabled
        if !reduced {
            // A precise, fast drop may arrive before the hover timeout.
            if flow.grouping != id { clearGroup() }
            beginGroup(id, on: icon, target: target, token: token)
        }
        let plate = folderPlate
        folderPlate = nil
        reset(commit: true)
        let result = token.site.receive(token.ids, target.action)
        guard !reduced, let plate, let result else {
            plate?.removeFromSuperview()
            token.finish(accepted: true, immediately: true)
            return true
        }

        landingPlate = plate
        landingImage = token.lifted
        setLandingFolder(result)
        flow.shift(slots.groupOffsets(displayed: target.order, source: source, target: id,
                                      stacked: Set(token.extra), earlier: earlier, in: rect, rtl: token.rtl), animated: false)
        // Let SwiftUI place the new indices before releasing their offsets.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.018) { [weak self, weak plate] in
            guard let self, let plate, self.landingPlate === plate else { return }
            self.flow.shift([:])
        }
        token.land(in: plate, frame: frame, slot: slot, newFolder: !(icon is LCHomeFolderIcon)) { [weak self, weak plate] in
            guard let self, let plate, self.landingPlate === plate else { return }
            self.landingPlate = nil
            self.landingImage = nil
            self.setLandingFolder(nil)
        }
        return true
    }

    private func clearGroup() {
        active?.foldWork?.cancel()
        active?.foldWork = nil
        groupWork?.cancel()
        groupWork = nil
        vacancyWork?.cancel()
        vacancyWork = nil
        vacancySince = nil
        if let plate = folderPlate {
            folderPlate = nil
            UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.10, delay: 0,
                           options: [.allowUserInteraction, .beginFromCurrentState]) {
                plate.transform = .identity
                plate.alpha = 0
            } completion: { _ in plate.removeFromSuperview() }
        }
        if flow.grouping != nil { flow.grouping = nil }
        lastAction = nil
    }

    private func highlight(_ target: Target?) {
        guard target?.action != lastAction || (target == nil && preview != nil) else { return }
        let pendingSince = vacancySince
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
            if preview?.area !== area {
                preview = nil
                let compact = token.extra.isEmpty ? [:] : slots.offsets(for: target.order, source: token.site.id,
                    in: area.convert(area.bounds, to: window), rtl: token.rtl)
                flow.shift(compact)
            }
            let work = DispatchWorkItem { [weak self, weak token] in
                guard let self, let token, self.active === token, self.lastAction == .group(id),
                      let view = self.controls.allObjects.first(where: { $0.site?.id == id }) else { return }
                self.beginGroup(id, on: view, target: target, token: token)
            }
            groupWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + LCHomeFolderMotion.hover, execute: work)
        case .takeOut, .move:
            if case .takeOut = target.action, !token.exited { return }
            // Coalesce moving insertion targets instead of restarting a
            // debounce on each boundary. A fast sweep must still open gaps.
            if preview?.area === area, preview?.order == target.order {
                preview = target
                return
            }
            let now = CACurrentMediaTime()
            let since = pendingSince ?? now
            vacancySince = since
            let current = preview?.area === area ? preview?.order : slots.ids
            let old = current?.firstIndex(of: token.site.id)
            let next = target.order.firstIndex(of: token.site.id)
            let distant = old.map { i in next.map { abs($0 - i) > 1 } ?? false } ?? false
            let interval = LCHomeFolderMotion.vacancy * (distant ? 0.45 : 1)
            let delay = max(0, interval - (now - since))
            let work = DispatchWorkItem { [weak self, weak token, weak window] in
                guard let self, let token, let window, self.active === token,
                      self.lastAction == target.action, area.window === window,
                      area.slots?.ids == slots.ids else { return }
                self.vacancySince = nil
                self.vacancyWork = nil
                self.preview = target
                let shifts = slots.offsets(for: target.order, source: token.site.id,
                                           in: area.convert(area.bounds, to: window), rtl: token.rtl)
                self.flow.shift(shifts)
            }
            vacancyWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        }
    }
}
