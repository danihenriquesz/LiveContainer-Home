// LiveContainer Home • 2026-12-17
import UIKit

struct LCHomePin {
    let showDock: Bool
    let pinned: Bool
    let enabled: Bool
    let site: LCHomeDragSite?
    let takeOut: (() -> Void)?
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
        backgroundColor = .secondarySystemBackground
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
        didSet { alpha = isHighlighted ? 0.65 : 1 }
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
