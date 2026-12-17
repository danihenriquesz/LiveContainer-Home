// LiveContainer Home • 2026-12-17
import UIKit

struct LCHomePin {
    let pinned: Bool
    let enabled: Bool
    let toggle: () -> Void
}

// The existing banner controller owns the tap, authentication, window
// restoration and context menu. This control only draws its compact face.
final class LCHomeIcon: UIControl {
    private let image = UIImageView()
    private let badge = UIImageView(image: UIImage(systemName: "lock.circle.fill"))
    private let progress = CAShapeLayer()
    private let shade = CALayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .secondarySystemBackground
        isAccessibilityElement = true
        clipsToBounds = true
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
    }

    required init?(coder: NSCoder) { nil }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.65 : 1 }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.width * 0.224
        image.frame = bounds
        badge.frame = CGRect(x: bounds.maxX - 21, y: 3, width: 18, height: 18)
        shade.frame = bounds
        progress.frame = bounds
        progress.path = UIBezierPath(
            arcCenter: CGPoint(x: bounds.midX, y: bounds.midY),
            radius: min(bounds.width, bounds.height) * 0.29,
            startAngle: -.pi / 2, endAngle: .pi * 1.5, clockwise: true
        ).cgPath
    }

    func update(model: LCAppModel, dark: Bool) {
        image.image = model.appInfo.iconIsDarkIcon(dark) ?? UIImage(systemName: "app.fill")
        isEnabled = !model.isAppRunning && !model.isSigningInProgress
        badge.isHidden = !model.uiIsLocked || model.isSigningInProgress
        shade.isHidden = !model.isSigningInProgress
        progress.isHidden = shade.isHidden
        progress.strokeEnd = max(0.025, min(1, CGFloat(model.signProgress)))
        accessibilityTraits = isEnabled ? .button : [.button, .notEnabled]
        accessibilityLabel = model.displayName
        accessibilityHint = "lc.home.press".loc
        accessibilityValue = model.isSigningInProgress
            ? NumberFormatter.localizedString(from: NSNumber(value: model.signProgress), number: .percent)
            : (model.uiContainers.count > 1 ? model.uiSelectedContainer?.name : nil)
    }
}
