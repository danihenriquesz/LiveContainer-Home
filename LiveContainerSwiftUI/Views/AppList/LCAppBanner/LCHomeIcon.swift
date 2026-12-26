// LiveContainer Home • 2026-12-17
import UIKit

// Keep only the live result buttons. Submission goes through the banner’s
// normal tap target, which handles locks, signing and existing windows.
@MainActor
final class LCHomeSearchTargets {
    private let icons = NSMapTable<NSString, LCHomeIcon>.strongToWeakObjects()
    func register(_ icon: LCHomeIcon, id: String) { icons.setObject(icon, forKey: id as NSString) }
    func open(_ id: String) {
        guard let icon = icons.object(forKey: id as NSString), icon.window != nil,
              icon.isEnabled, icon.site == nil else { return }
        icon.sendActions(for: .touchUpInside)
    }
}

struct LCHomePin {
    let showDock: Bool
    let pinned: Bool
    let enabled: Bool
    let site: LCHomeDragSite?
    let takeOut: (() -> Void)?
    var searchResult: ((LCHomeIcon) -> Void)? = nil
    let toggle: () -> Void
}

// A small two-window glyph stays inside the icon, even with large icons
// or a right-to-left interface. Its background keeps it legible on photos.
final class LCMultitaskBadge: UIView {
    private let glyph = UIImageView(image: UIImage(systemName: "rectangle.on.rectangle",
        withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .bold)))

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(white: 0.06, alpha: 0.84)
        layer.borderWidth = 0.75
        layer.borderColor = UIColor.white.withAlphaComponent(0.82).cgColor
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        glyph.contentMode = .scaleAspectFit
        glyph.tintColor = .white
        addSubview(glyph)
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.width / 2
        glyph.frame = bounds.insetBy(dx: 3, dy: 3)
    }
}

// The existing banner controller owns the tap, authentication, window
// restoration and context menu. This control only draws its compact face.
final class LCHomeIcon: LCHomeDragControl {
    override func artwork() -> UIImage { image.image ?? super.artwork() }

    private let image = UIImageView()
    private let badge = UIImageView(image: UIImage(systemName: "lock.circle.fill"))
    private let windows = LCMultitaskBadge(frame: .zero)
    private let progress = CAShapeLayer()
    private let shade = CALayer()
    private var drawnBounds = CGRect.null

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        isAccessibilityElement = true
        // Keep a fixed shadow outline on the outer layer. Only the image and
        // optional signing shade need rounded corners, not the whole hierarchy.
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.17
        layer.shadowRadius = 4
        layer.shadowOffset = CGSize(width: 0, height: 2)
        image.clipsToBounds = true
        image.layer.cornerCurve = .continuous
        shade.cornerCurve = .continuous
        layer.cornerCurve = .continuous
        layer.borderWidth = 0.5
        layer.borderColor = UIColor.white.withAlphaComponent(0.18).cgColor
        image.contentMode = .scaleAspectFill
        addSubview(image)
        shade.backgroundColor = UIColor.black.withAlphaComponent(0.52).cgColor
        layer.addSublayer(shade)
        progress.fillColor = UIColor.clear.cgColor
        progress.strokeColor = UIColor.white.cgColor
        progress.lineWidth = 3
        progress.lineCap = .round
        layer.addSublayer(progress)
        badge.tintColor = .white
        badge.backgroundColor = .black
        badge.clipsToBounds = true
        badge.layer.cornerRadius = 9
        addSubview(badge)
        addSubview(windows)
    }

    required init?(coder: NSCoder) { nil }

    override var isHighlighted: Bool {
        didSet {
            guard oldValue != isHighlighted else { return }
            // Darken the artwork, without showing the wallpaper through it.
            if isHighlighted || UIAccessibility.isReduceMotionEnabled {
                image.alpha = isHighlighted ? 0.66 : 1
            } else {
                UIView.animate(withDuration: 0.13, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
                    self.image.alpha = 1
                }
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard drawnBounds != bounds else { return }
        drawnBounds = bounds
        let radius = bounds.width * 0.224
        layer.cornerRadius = radius
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: radius).cgPath
        image.layer.cornerRadius = radius
        shade.cornerRadius = radius
        image.frame = bounds
        let size = min(19, max(15, (bounds.width * 0.29).rounded()))
        badge.frame = CGRect(x: 3, y: 3, width: size, height: size)
        badge.layer.cornerRadius = size / 2
        windows.frame = CGRect(x: bounds.maxX - size - 3, y: 3, width: size, height: size)
        shade.frame = bounds
        progress.frame = bounds
        progress.path = UIBezierPath(
            arcCenter: CGPoint(x: bounds.midX, y: bounds.midY),
            radius: min(bounds.width, bounds.height) * 0.29,
            startAngle: -.pi / 2, endAngle: .pi * 1.5, clockwise: true
        ).cgPath
    }

    func update(model: LCAppModel, dark: Bool, multitask: Bool) {
        let icon = model.homeIcon(dark)
        if image.image !== icon { image.image = icon }
        isEnabled = !model.isAppRunning && !model.isSigningInProgress
        badge.isHidden = !model.uiIsLocked || model.isSigningInProgress
        windows.isHidden = !multitask || model.isSigningInProgress
        shade.isHidden = !model.isSigningInProgress
        progress.isHidden = shade.isHidden
        progress.strokeEnd = max(0.025, min(1, CGFloat(model.signProgress)))
        accessibilityTraits = isEnabled ? .button : [.button, .notEnabled]
        accessibilityLabel = model.homeName
        accessibilityHint = "lc.home.press".loc
        if model.isSigningInProgress {
            accessibilityValue = NumberFormatter.localizedString(from: NSNumber(value: model.signProgress), number: .percent)
        } else {
            var details: [String] = []
            if multitask { details.append("lc.home.opensInWindow".loc) }
            if model.uiContainers.count > 1, let name = model.uiSelectedContainer?.name { details.append(name) }
            accessibilityValue = details.isEmpty ? nil : details.joined(separator: ", ")
        }
    }
}

// Only the icon and the virtual host animate. Native scenes, authentication
// and the system-controlled relaunch have their own presentation.
@MainActor
@objc(LCHomeLaunch)
final class LCHomeLaunch: NSObject {
    @MainActor private final class Anchor {
        weak var icon: LCHomeIcon?
        let item: String?
        init(_ icon: LCHomeIcon) {
            self.icon = icon
            item = icon.site?.id
        }
    }
    private static let anchors = NSMapTable<UIView, Anchor>.weakToStrongObjects()
    private static let animationKey = "home.window.zoom"

    private static func source(_ icon: UIView?, in parent: UIView) -> CGRect? {
        guard let icon = icon as? LCHomeIcon, let window = (parent as? UIWindow) ?? parent.window,
              icon.window === window, !icon.bounds.isEmpty, !icon.isHidden,
              icon.site?.owner.isDragging != true else { return nil }
        let frame = icon.convert(icon.bounds, to: parent)
        guard parent.bounds.contains(CGPoint(x: frame.midX, y: frame.midY)) else { return nil }
        return frame
    }

    // Let signing and relaunch proceed immediately. A foreground handoff
    // can interrupt this non-interactive visual at any point.
    static func handoff(from icon: LCHomeIcon) {
        guard let window = icon.window, let rect = source(icon, in: window),
              window.windowScene?.activationState == .foregroundActive,
              !UIAccessibility.isReduceMotionEnabled else { return }
        let cover = UIView(frame: rect)
        cover.isUserInteractionEnabled = false
        cover.accessibilityElementsHidden = true
        cover.clipsToBounds = true
        cover.layer.cornerCurve = .continuous
        cover.layer.cornerRadius = rect.width * 0.224
        cover.backgroundColor = .systemBackground
        let mark = UIImageView(image: icon.artwork())
        mark.frame = cover.bounds
        mark.autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin, .flexibleTopMargin, .flexibleBottomMargin]
        mark.layer.cornerRadius = cover.layer.cornerRadius
        mark.layer.cornerCurve = .continuous
        mark.clipsToBounds = true
        cover.addSubview(mark)
        window.addSubview(cover)
        LCHomeMotion().moved(in: window, ending: true)
        let duration = LCHomeLaunchMotion.open
        let expansion = UIViewPropertyAnimator(duration: duration, controlPoint1: CGPoint(x: 0.17, y: 0.58),
                                               controlPoint2: CGPoint(x: 0.27, y: 1)) {
            cover.frame = window.bounds
            cover.layer.cornerRadius = min(50, window.safeAreaInsets.bottom + 8)
        }
        expansion.addCompletion { _ in cover.removeFromSuperview() }
        expansion.startAnimation()
        UIView.animate(withDuration: 0.13, delay: duration - 0.13, options: .allowUserInteraction) {
            cover.alpha = 0
        }
    }

    @objc(openWindow:fromIcon:)
    @discardableResult
    static func open(_ host: UIView, from icon: UIView?) -> Bool {
        guard let icon = icon as? LCHomeIcon, let parent = host.superview, let rect = source(icon, in: parent),
              !host.bounds.isEmpty else { return false }
        anchors.setObject(Anchor(icon), forKey: host)
        animate(host, rect: rect, closing: false)
        return true
    }

    @objc(closeWindow:completion:)
    static func close(_ host: UIView, completion: @escaping () -> Void) -> Bool {
        guard let anchor = anchors.object(forKey: host) else { return false }
        anchors.removeObject(forKey: host)
        guard let parent = host.superview, !host.isHidden, host.alpha > 0, !host.bounds.isEmpty else {
            completion()
            return true
        }
        host.isUserInteractionEnabled = false
        // A page may be recycled or filtered while a guest is running.
        let rect = anchor.item == anchor.icon?.site?.id ? source(anchor.icon, in: parent) : nil
        CATransaction.begin()
        CATransaction.setCompletionBlock(completion)
        animate(host, rect: rect, closing: true)
        CATransaction.commit()
        return true
    }

    private static func animate(_ host: UIView, rect: CGRect?, closing: Bool) {
        let reduced = UIAccessibility.isReduceMotionEnabled || rect == nil
        LCHomeMotion().moved(in: host.window, ending: true)
        let group = CAAnimationGroup()
        group.duration = reduced ? 0.13 : (closing ? LCHomeLaunchMotion.close : LCHomeLaunchMotion.open)
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = closing ? (host.layer.presentation()?.opacity ?? 1) : 0
        fade.toValue = closing ? 0 : 1
        fade.duration = reduced ? group.duration : 0.105
        fade.beginTime = closing ? group.duration - fade.duration : 0
        fade.fillMode = .both
        group.animations = [fade]
        if !reduced, let rect {
            let frame = CGRect(origin: CGPoint(x: host.center.x - host.bounds.width / 2,
                                               y: host.center.y - host.bounds.height / 2), size: host.bounds.size)
            let origin = LCHomeLaunchMotion.origin(icon: rect, target: frame)
            let small = CATransform3DMakeAffineTransform(CGAffineTransform(
                translationX: origin.x, y: origin.y).scaledBy(x: origin.sx, y: origin.sy))
            let zoom = CABasicAnimation(keyPath: "transform")
            let current = host.layer.presentation()?.transform ?? host.layer.transform
            zoom.fromValue = NSValue(caTransform3D: closing ? current : small)
            zoom.toValue = NSValue(caTransform3D: closing ? small : host.layer.transform)
            zoom.duration = group.duration
            zoom.timingFunction = closing
                ? CAMediaTimingFunction(controlPoints: 0.26, 0.05, 0.32, 1)
                : CAMediaTimingFunction(controlPoints: 0.17, 0.58, 0.27, 1)
            group.animations = [fade, zoom]
        }
        if closing {
            group.isRemovedOnCompletion = false
            group.fillMode = .forwards
        }
        LCHomeMotion.pace(group, in: host.window)
        host.layer.add(group, forKey: animationKey)
    }
}
