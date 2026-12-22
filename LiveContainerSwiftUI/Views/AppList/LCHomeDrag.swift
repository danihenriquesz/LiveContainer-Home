// Local launcher moves only. UIKit handles the hold, lift, tracking, cancellation
// and landing. SwiftUI receives one edit on release, never per finger movement.
import SwiftUI
import UIKit

struct LCHomeDragSite {
    let owner: LCHomeDrag
    let id: String
    let zone: LCHomeZone
    let turnPage: (Int) -> Void
    let receive: (String, LCHomeDrop) -> Void
}

class LCHomeDragControl: UIControl {
    private var drag: UIDragInteraction?
    var site: LCHomeDragSite? {
        didSet {
            if oldValue?.owner === site?.owner { return }
            oldValue?.owner.unregister(self)
            if let drag { removeInteraction(drag) }
            drag = nil
            guard let site else { return }
            let source = UIDragInteraction(delegate: site.owner)
            source.isEnabled = true
            addInteraction(source)
            drag = source
            if window != nil { site.owner.register(self) }
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { site?.owner.register(self) }
        else { site?.owner.unregister(self) }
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
final class LCHomeDrag: NSObject, ObservableObject, UIDragInteractionDelegate, UIDropInteractionDelegate {
    private final class Token {
        let site: LCHomeDragSite
        let image: UIImage
        let size: CGSize
        let rtl: Bool
        var landing: CGPoint?
        var grouping = false

        @MainActor init(site: LCHomeDragSite, control: LCHomeDragControl) {
            self.site = site
            image = control.artwork()
            size = control.bounds.size
            rtl = control.effectiveUserInterfaceLayoutDirection == .rightToLeft
        }

        @MainActor func preview() -> UIDragPreview {
            let view = UIImageView(image: image)
            view.frame = CGRect(origin: .zero, size: size)
            view.contentMode = .scaleAspectFill
            view.clipsToBounds = true
            let params = UIDragPreviewParameters()
            params.visiblePath = UIBezierPath(roundedRect: view.bounds, cornerRadius: size.width * 0.224)
            params.backgroundColor = .clear
            return UIDragPreview(view: view, parameters: params)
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
    private lazy var destination = UIDropInteraction(delegate: self)
    private let feedback = UISelectionFeedbackGenerator()
    private let indicator = UIView()
    private weak var active: Token?
    private weak var highlighted: UIView?
    private var lastAction: LCHomeDrop?
    private var edge = 0
    private var turn: DispatchWorkItem?
    var isDragging: Bool { active != nil }

    func register(_ icon: LCHomeDragControl) {
        controls.add(icon)
        invalidateSlots()
    }

    func unregister(_ icon: LCHomeDragControl) {
        controls.remove(icon)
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

    func dragInteraction(_ interaction: UIDragInteraction, itemsForBeginning session: UIDragSession) -> [UIDragItem] {
        guard active == nil, let icon = interaction.view as? LCHomeDragControl,
              let window = icon.window, !icon.bounds.isEmpty, icon.isEnabled,
              let site = icon.site, site.owner === self else { return [] }
        // One destination spans the gaps between tiles. It accepts only the
        // token created in this window and is removed when the session ends.
        if destination.view !== window { window.addInteraction(destination) }
        let token = Token(site: site, control: icon)
        let provider = NSItemProvider()
        provider.registerObject(token.image, visibility: .ownProcess)
        let item = UIDragItem(itemProvider: provider)
        item.localObject = token
        item.previewProvider = { token.preview() }
        return [item]
    }

    func dragInteraction(_ interaction: UIDragInteraction, previewForLifting item: UIDragItem,
                         session: UIDragSession) -> UITargetedDragPreview? {
        guard let token = item.localObject as? Token, let icon = interaction.view,
              let window = icon.window else { return nil }
        let preview = token.preview()
        let center = icon.convert(CGPoint(x: icon.bounds.midX, y: icon.bounds.midY), to: window)
        return UITargetedDragPreview(view: preview.view, parameters: preview.parameters,
                                     target: UIDragPreviewTarget(container: window, center: center))
    }

    func dragInteraction(_ interaction: UIDragInteraction, sessionIsRestrictedToDraggingApplication session: UIDragSession) -> Bool { true }
    func dragInteraction(_ interaction: UIDragInteraction, sessionAllowsMoveOperation session: UIDragSession) -> Bool { true }

    func dragInteraction(_ interaction: UIDragInteraction, sessionWillBegin session: UIDragSession) {
        guard let token = session.items.first?.localObject as? Token else { return }
        active = token
        feedback.prepare()
        (interaction.view as? UIControl)?.cancelTracking(with: nil)
        interaction.view?.interactions.compactMap { $0 as? UIContextMenuInteraction }
            .forEach { $0.dismissMenu() }
    }

    func dragInteraction(_ interaction: UIDragInteraction, sessionDidMove session: UIDragSession) {
        guard let token = active, let window = destination.view else { return }
        let x = session.location(in: window).x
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
        cancelTurn()
        highlight(nil)
        active = nil
        invalidateSlots()
        destination.view?.removeInteraction(destination)
    }

    func dragInteraction(_ interaction: UIDragInteraction, session: UIDragSession, didEndWith operation: UIDropOperation) {
        cancel()
    }

    func dragInteraction(_ interaction: UIDragInteraction, sessionDidTransferItems session: UIDragSession) {
        cancelTurn()
    }

    private func source(_ session: UIDropSession) -> Token? {
        guard session.localDragSession != nil, session.items.count == 1,
              let token = session.items.first?.localObject as? Token, token.site.owner === self else { return nil }
        return token
    }

    func dropInteraction(_ interaction: UIDropInteraction, canHandle session: UIDropSession) -> Bool {
        source(session) != nil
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

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: UIDropSession) -> UIDropProposal {
        guard let token = source(session), token === active, let window = interaction.view,
              let target = target(for: token, at: session.location(in: window), in: window) else {
            highlight(nil)
            return UIDropProposal(operation: .cancel)
        }
        if lastAction != target.action || highlighted !== target.control {
            highlight(target)
            remember(target, for: token)
        }
        return UIDropProposal(operation: .move)
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidExit session: UIDropSession) {
        highlight(nil)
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

    func dropInteraction(_ interaction: UIDropInteraction, previewForDropping item: UIDragItem,
                         withDefault preview: UITargetedDragPreview) -> UITargetedDragPreview? {
        guard let token = item.localObject as? Token, let window = interaction.view,
              let center = token.landing else { return nil }
        let scale: CGFloat = token.grouping && !UIAccessibility.isReduceMotionEnabled ? 0.28 : 1
        return preview.retargetedPreview(with: UIDragPreviewTarget(container: window, center: center,
                                                                  transform: CGAffineTransform(scaleX: scale, y: scale)))
    }

    func dropInteraction(_ interaction: UIDropInteraction, performDrop session: UIDropSession) {
        guard let token = source(session), token === active, let window = interaction.view,
              let target = target(for: token, at: session.location(in: window), in: window) else { return }
        remember(target, for: token)
        cancelTurn()
        highlight(nil)
        active = nil
        invalidateSlots()
        token.site.receive(token.site.id, target.action)
    }

    private func highlight(_ target: Target?) {
        guard target?.action != lastAction || highlighted !== target?.control else { return }
        highlighted?.layer.removeAnimation(forKey: "home.drop")
        indicator.removeFromSuperview()
        lastAction = target?.action
        highlighted = target?.control
        guard let target, let window = destination.view else { return }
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
