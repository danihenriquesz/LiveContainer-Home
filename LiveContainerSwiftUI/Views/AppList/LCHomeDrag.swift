// LiveContainer Home • Local drag and drop. UIKit arbitrates the hold between
// the icon's original context menu and UIDragInteraction on the very same view.
import SwiftUI
import UIKit

struct LCHomeDragSite {
    let owner: LCHomeDrag
    let app: String
    let folder: String?
    let turnPage: (Int) -> Void
    let receive: (String) -> Void
}

@MainActor
final class LCHomeDrag: NSObject, ObservableObject, UIDragInteractionDelegate, UIDropInteractionDelegate {
    private final class Token {
        weak var owner: LCHomeDrag?
        let app: String
        let folder: String?
        init(_ site: LCHomeDragSite) {
            owner = site.owner
            app = site.app
            folder = site.folder
        }
    }

    private weak var active: Token?
    var isDragging: Bool { active != nil }
    private weak var highlighted: UIView?
    private var edge = 0
    private var turn: DispatchWorkItem?

    func dragInteraction(_ interaction: UIDragInteraction, itemsForBeginning session: UIDragSession) -> [UIDragItem] {
        guard active == nil, let icon = interaction.view as? LCHomeIcon, icon.isEnabled,
              let site = icon.site, site.owner === self else { return [] }
        // Only the in-process token has a meaning. No file, bundle ID or app data is exported.
        let provider = NSItemProvider()
        provider.registerDataRepresentation(forTypeIdentifier: "com.kdt.livecontainer.home-tile",
                                            visibility: .ownProcess) { completion in
            completion(Data([1]), nil)
            return nil
        }
        let item = UIDragItem(itemProvider: provider)
        item.localObject = Token(site)
        return [item]
    }

    func dragInteraction(_ interaction: UIDragInteraction, sessionIsRestrictedToDraggingApplication session: UIDragSession) -> Bool { true }
    func dragInteraction(_ interaction: UIDragInteraction, sessionAllowsMoveOperation session: UIDragSession) -> Bool { true }

    func dragInteraction(_ interaction: UIDragInteraction, sessionWillBegin session: UIDragSession) {
        guard let token = session.items.first?.localObject as? Token else { return }
        active = token
        (interaction.view as? UIControl)?.cancelTracking(with: nil)
        // The finger can start moving after the system has displayed a menu.
        interaction.view?.interactions.compactMap { $0 as? UIContextMenuInteraction }
            .forEach { $0.dismissMenu() }
    }

    func dragInteraction(_ interaction: UIDragInteraction, sessionDidMove session: UIDragSession) {
        guard let token = active, token.folder == nil,
              let icon = interaction.view as? LCHomeIcon, let site = icon.site,
              let window = icon.window else { return }
        let x = session.location(in: window).x
        let side = x < 22 ? -1 : (x > window.bounds.width - 22 ? 1 : 0)
        guard side != edge else { return }
        cancelTurn()
        guard side != 0 else { return }
        edge = side
        let relative = icon.effectiveUserInterfaceLayoutDirection == .rightToLeft ? -side : side
        let work = DispatchWorkItem { [weak self, weak token] in
            guard let self, let token, self.active === token, self.edge == side else { return }
            self.highlight(nil)
            site.turnPage(relative)
        }
        turn = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55, execute: work)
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
    }

    func dragInteraction(_ interaction: UIDragInteraction, session: UIDragSession, didEndWith operation: UIDropOperation) {
        cancel()
    }

    private func source(_ interaction: UIDropInteraction, _ session: UIDropSession, preview: Bool = false) -> Token? {
        guard session.localDragSession != nil, session.items.count == 1,
              let token = session.items.first?.localObject as? Token, token.owner === self,
              preview || token === active else { return nil }
        if let site = (interaction.view as? LCHomeIcon)?.site {
            guard token.folder == nil, site.folder == nil, site.owner === self, token.app != site.app else { return nil }
        } else if let surface = interaction.view as? LCHomeDropControl {
            guard token.folder == surface.outsideFolder else { return nil }
        } else {
            return nil
        }
        return token
    }

    func dropInteraction(_ interaction: UIDropInteraction, canHandle session: UIDropSession) -> Bool {
        // UIKit can ask about eligible destinations before sessionWillBegin.
        source(interaction, session, preview: true) != nil
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: UIDropSession) -> UIDropProposal {
        guard source(interaction, session) != nil else {
            highlight(nil)
            return UIDropProposal(operation: .cancel)
        }
        highlight(interaction.view)
        return UIDropProposal(operation: .move)
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidExit session: UIDropSession) {
        if highlighted === interaction.view { highlight(nil) }
    }

    func dropInteraction(_ interaction: UIDropInteraction, performDrop session: UIDropSession) {
        guard let token = source(interaction, session) else { return }
        let action = (interaction.view as? LCHomeIcon)?.site?.receive
            ?? (interaction.view as? LCHomeDropControl)?.receive
        cancel()
        action?(token.app)
    }

    private func highlight(_ view: UIView?) {
        guard view !== highlighted else { return }
        highlighted?.layer.removeAnimation(forKey: "home.drop")
        (highlighted as? LCHomeDropControl)?.layer.borderWidth = 0
        highlighted = view
        guard let view else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        if let folder = view as? LCHomeDropControl {
            if folder.outsideFolder != nil { return }
            folder.layer.cornerRadius = folder.bounds.width * 0.224
            folder.layer.cornerCurve = .continuous
            folder.layer.borderColor = UIColor.white.cgColor
            folder.layer.borderWidth = 2.5
        }
        let pulse = CABasicAnimation(keyPath: "transform.scale")
        pulse.fromValue = 1
        pulse.toValue = UIAccessibility.isReduceMotionEnabled ? 1 : 1.13
        pulse.duration = 0.15
        pulse.fillMode = .forwards
        pulse.isRemovedOnCompletion = false
        view.layer.add(pulse, forKey: "home.drop")
    }
}

// Transparent drop targets sit on folder thumbnails and outside an open folder.
final class LCHomeDropControl: UIControl {
    var outsideFolder: String?
    var tapped: (() -> Void)?
    var receive: ((String) -> Void)?
    @objc func activate() { tapped?() }
    override func accessibilityActivate() -> Bool { activate(); return true }
}

struct LCHomeDropSurface: UIViewRepresentable {
    let drag: LCHomeDrag
    var outsideFolder: String? = nil
    let label: String
    let tap: () -> Void
    let receive: (String) -> Void

    func makeUIView(context: Context) -> LCHomeDropControl {
        let control = LCHomeDropControl()
        control.addTarget(control, action: #selector(LCHomeDropControl.activate), for: .touchUpInside)
        control.addInteraction(UIDropInteraction(delegate: drag))
        control.isAccessibilityElement = true
        control.accessibilityTraits = .button
        return control
    }

    func updateUIView(_ control: LCHomeDropControl, context: Context) {
        control.accessibilityLabel = label
        control.outsideFolder = outsideFolder
        control.tapped = tap
        control.receive = receive
    }
}
