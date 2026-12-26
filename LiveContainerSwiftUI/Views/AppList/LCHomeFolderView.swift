// LiveContainer Home • Folder presentation. The app tiles inside reuse the
// normal launcher controllers, including authentication and container menus.
import SwiftUI
import UIKit

enum LCHomeFolderText {
    private final class Resources {}
    private static func label(_ key: String, _ fallback: String) -> String {
        Bundle(for: Resources.self).localizedString(forKey: key, value: fallback, table: "HomeFolders")
    }
    static let edit = label("edit", "Edit")
    static let suggestions = label("suggestions", "Suggested apps")
    static let more = label("more", "Show more")
    static let less = label("less", "Show less")
    static let keepApps = label("keepApps", "All apps will stay on the Home Screen.")
    static let folder = label("folder", "Folder")
    static let rename = label("rename", "Rename folder")
    static let remove = label("remove", "Remove from Folder")
    static let dissolve = label("dissolve", "Ungroup apps")
    static let done = label("done", "Done")
    static let outside = label("outside", "Drag an app outside the folder to take it out.")
    static let newFolder = label("newFolder", "New folder")
}

// The closed folder itself is the drag source. Its nine icon views are also
// used to build the lifted preview, with no snapshot of a transparent overlay.
final class LCHomeFolderIcon: LCHomeDragControl {
    static func tint(_ color: UIColor, dim: Double) -> UIColor {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        guard color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
            return UIColor(white: 0.55, alpha: 1)
        }
        let luma = red * 0.213 + green * 0.715 + blue * 0.072
        let strength = CGFloat(1 - min(1, max(0, dim)))
        func channel(_ c: CGFloat) -> CGFloat {
            min(1, max(0, 0.25 + (luma * 0.23 + c * 0.39) * strength))
        }
        return UIColor(red: channel(red), green: channel(green), blue: channel(blue), alpha: 1)
    }

    private let face = UIView()
    private let thumbnails = (0..<9).map { _ in UIImageView() }
    private(set) var memberCount = 0
    var open: ((Bool, CGRect) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        face.isUserInteractionEnabled = false
        face.accessibilityElementsHidden = true
        face.layer.cornerCurve = .continuous
        face.clipsToBounds = true
        addSubview(face)
        isAccessibilityElement = true
        accessibilityTraits = .button
        for image in thumbnails {
            image.contentMode = .scaleAspectFill
            image.layer.cornerCurve = .continuous
            image.clipsToBounds = true
            face.addSubview(image)
        }
        addTarget(self, action: #selector(activate), for: .touchUpInside)
    }
    required init?(coder: NSCoder) { nil }

    // Keep the control, its title and its hit target in place. UIKit swaps
    // only the artwork in the same transaction that removes the flying icon.
    func coverArtwork(_ covered: Bool) {
        if face.isHidden != covered { face.isHidden = covered }
    }

    func display(_ images: [UIImage?], count: Int, tint: UIColor) {
        face.backgroundColor = tint
        memberCount = count
        for (i, thumb) in thumbnails.enumerated() {
            let image = i < images.count ? images[i] : nil
            if thumb.image !== image { thumb.image = image }
            thumb.isHidden = image == nil
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        face.frame = bounds
        face.layer.cornerRadius = w * 0.224
        let rtl = effectiveUserInterfaceLayoutDirection == .rightToLeft
        for (i, image) in thumbnails.enumerated() {
            image.frame = LCHomeFolderMotion.thumbnail(i, in: bounds, rtl: rtl)
            image.layer.cornerRadius = image.bounds.width * 0.224
        }
    }

    func reveal(editing: Bool) {
        guard site?.owner.isDragging != true, let window else { return }
        let center = convert(CGPoint(x: bounds.midX, y: bounds.midY), to: window)
        open?(editing, CGRect(x: center.x - bounds.width / 2, y: center.y - bounds.height / 2,
                              width: bounds.width, height: bounds.height))
    }

    @objc private func activate() { reveal(editing: false) }
    override func accessibilityActivate() -> Bool { activate(); return true }
}

struct LCHomeFolderPreview: UIViewRepresentable {
    let folder: LCHomeFolder
    let members: [LCHomeItem<LCAppModel>]
    let site: LCHomeDragSite
    @ObservedObject var flow: LCHomeReflow
    let tint: UIColor
    let pinned: Bool
    let canPin: Bool
    let showDock: Bool
    let open: (Bool, CGRect) -> Void
    let ungroup: () -> Void
    let pin: () -> Void
    @ObservedObject private var looks = LCHomeLooks.shared
    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) private var dark = false

    func makeUIView(context: Context) -> LCHomeFolderIcon { LCHomeFolderIcon(frame: .zero) }

    func updateUIView(_ icon: LCHomeFolderIcon, context: Context) {
        icon.site = site
        icon.coverArtwork(flow.landingFolder == folder.id)
        icon.open = open
        icon.accessibilityLabel = "\(LCHomeFolderText.folder), \(folder.name), \(members.count)"
        icon.accessibilityIdentifier = "home.folder"
        let visible = members.filter { $0.id != flow.extracted && !flow.stacked.contains($0.id) }
        icon.display(visible.prefix(9).map { $0.model.homeIcon(dark) }, count: visible.count, tint: tint)
        icon.actions = { [weak icon] in
            var actions = [UIAction(title: LCHomeFolderText.rename, image: UIImage(systemName: "pencil")) { [weak icon] _ in
                icon?.reveal(editing: true)
            }]
            if showDock {
                actions.append(UIAction(title: pinned ? "lc.home.unpin".loc : "lc.home.pin".loc,
                                        image: UIImage(systemName: pinned ? "pin.slash" : "pin"),
                                        attributes: canPin ? [] : .disabled) { _ in pin() })
            }
            actions.append(UIAction(title: LCHomeFolderText.dissolve, image: UIImage(systemName: "square.grid.2x2")) { _ in ungroup() })
            return UIMenu(title: folder.name, children: actions)
        }
    }
}

// Animate the material's blur radius rather than cross-fading a sharp
// launcher with a fully blurred duplicate. Keep the effect view opaque.
private struct LCHomeFolderBackdrop: UIViewRepresentable {
    let showing: Bool
    let reduced: Bool
    @Environment(\.accessibilityReduceTransparency) private var opaque

    final class Backdrop: UIVisualEffectView {
        var visible = false
        var solid = false
    }

    func makeUIView(context: Context) -> Backdrop { Backdrop(effect: nil) }

    func updateUIView(_ view: Backdrop, context: Context) {
        guard view.visible != showing || view.solid != opaque else { return }
        view.visible = showing
        view.solid = opaque
        UIView.animate(withDuration: reduced ? 0.12 : (showing ? 0.205 : 0.19), delay: 0,
                       options: [.allowUserInteraction, .beginFromCurrentState, .curveEaseInOut]) {
            view.effect = showing && !opaque ? UIBlurEffect(style: .systemUltraThinMaterial) : nil
            view.backgroundColor = showing && opaque ? UIColor(white: 0.16, alpha: 1) : .clear
        }
    }
}

// These parts live inside a separate hosting controller. Observe dismissal
// here as well, so captions vanish before they shrink into the thumbnail.
struct LCHomeFolderDetail: ViewModifier {
    @ObservedObject var session: LCHomeFolderSession
    var plate = false
    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    func body(content: Content) -> some View {
        let showing = appeared && !session.closing
        let duration = plate ? (showing ? 0.17 : 0.16) : (showing ? 0.08 : 0.035)
        let delay = plate ? (showing ? 0.0 : 0.105) : (showing ? 0.065 : 0.0)
        return content.opacity(showing ? 1 : 0)
            .animation(.easeOut(duration: reduced ? 0.1 : duration).delay(reduced ? 0 : delay), value: showing)
            .onAppear { appeared = true }
    }
}

// The source and identity stay together for the entire presentation. Closing
// updates only the overlay. A late completion can never close a newer folder.
@MainActor
final class LCHomeFolderSession: ObservableObject {
    let id: String
    let source: CGRect
    let rename: Bool
    @Published private(set) var closing = false

    init(id: String, source: CGRect, rename: Bool) {
        self.id = id
        self.source = source
        self.rename = rename
    }

    func dismiss() {
        if !closing { closing = true }
    }
}

// One layer carries the entire card from the real icon bounds to the resting
// panel. The title, hit surface and blur are never inside this transform.
private struct LCHomeFolderZoom<Card: View>: UIViewControllerRepresentable {
    let source: CGRect
    let closing: Bool
    let reduced: Bool
    let finished: () -> Void
    let card: Card

    func makeUIViewController(context: Context) -> LCHomeCardController {
        LCHomeCardController()
    }

    func updateUIViewController(_ controller: LCHomeCardController, context: Context) {
        // The title and its keyboard live in the parent. Anchor the fixed
        // grid to the top even on systems without safeAreaRegions.
        let content = card.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .ignoresSafeArea(.keyboard)
        controller.update(AnyView(content), source: source, closing: closing, reduced: reduced, finished: finished)
    }
}

private final class LCHomeCardController: UIViewController {
    private let host = UIHostingController(rootView: AnyView(EmptyView()))
    private let motion = LCHomeMotion()
    private var source = CGRect.zero
    private var closing = false
    private var reduced = false
    private var opened = false
    private var finished: (() -> Void)?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        // The parent has already accounted for the window's safe area.
        // A second keyboard inset would recenter the icons by half the
        // overlap between this card and the keyboard while renaming.
        if #available(iOS 16.4, *) { host.safeAreaRegions = [] }
        addChild(host)
        host.view.backgroundColor = .clear
        host.view.isHidden = true
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }

    func update(_ card: AnyView, source: CGRect, closing: Bool, reduced: Bool, finished: @escaping () -> Void) {
        guard !self.closing else { return }
        loadViewIfNeeded()
        self.source = source
        self.reduced = reduced
        if closing {
            self.closing = true
            self.finished = finished
            view.isUserInteractionEnabled = false
            if opened { animate(closing: true) }
            else { DispatchQueue.main.async { [weak self] in self?.finish() } }
        } else {
            host.rootView = card
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        host.view.frame = view.bounds
        openIfReady()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        openIfReady()
    }

    private func openIfReady() {
        guard !opened, !closing, view.window != nil, !view.bounds.isEmpty else { return }
        opened = true
        host.view.frame = view.bounds
        host.view.isHidden = false
        host.view.layoutIfNeeded()
        animate(closing: false)
    }

    private func finish() {
        let callback = finished
        finished = nil
        callback?()
    }

    private func animate(closing: Bool) {
        let window = view.window
        motion.moved(in: window, ending: true)
        let layer = host.view.layer
        let box = view.convert(source, from: window)
        let fromIcon = CGAffineTransform(translationX: box.midX - view.bounds.midX, y: box.midY - view.bounds.midY)
            .scaledBy(x: box.width / max(1, view.bounds.width), y: box.height / max(1, view.bounds.height))
        let small = CATransform3DMakeAffineTransform(fromIcon)
        let duration = reduced ? 0.12 : (closing ? LCHomeFolderMotion.close : LCHomeFolderMotion.open)
        let change = CABasicAnimation(keyPath: reduced ? "opacity" : "transform")
        if reduced {
            change.fromValue = closing ? 1 : 0
            change.toValue = closing ? 0 : 1
        } else {
            // A quick tap outside reverses from the visible frame.
            let current = layer.presentation()?.transform ?? CATransform3DIdentity
            change.fromValue = NSValue(caTransform3D: closing ? current : small)
            change.toValue = NSValue(caTransform3D: closing ? small : CATransform3DIdentity)
        }
        change.timingFunction = closing
            ? CAMediaTimingFunction(controlPoints: 0.26, 0.08, 0.35, 1)
            : CAMediaTimingFunction(controlPoints: 0.22, 0.20, 0.15, 1)
        change.duration = duration
        LCHomeMotion.pace(change, in: window)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if closing {
            // Hold the final frame until SwiftUI removes this controller.
            change.fillMode = .forwards
            change.isRemovedOnCompletion = false
            CATransaction.setCompletionBlock { [weak self] in self?.finish() }
        }
        layer.add(change, forKey: "home.folder.zoom")
        CATransaction.commit()
    }
}

struct LCHomeFolderPanel<Tile: View>: View {
    let folder: LCHomeFolder
    let members: [LCHomeItem<LCAppModel>]
    @ObservedObject var drag: LCHomeDrag
    @Binding var receded: Bool
    let style: LCHomeLauncherStyle
    @ObservedObject var session: LCHomeFolderSession
    let finished: () -> Void
    let rename: (String) -> Void
    let tile: (LCHomeItem<LCAppModel>, CGFloat, @escaping (Int) -> Void) -> Tile
    @State private var page = 0
    @State private var draft = ""
    @State private var editing = false
    @State private var appeared = false
    @State private var selectName = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let metrics = LCHomeFolderMetrics(size: proxy.size, safeTop: proxy.safeAreaInsets.top,
                                              safeBottom: proxy.safeAreaInsets.bottom)
            let showing = appeared && !session.closing
            ZStack(alignment: .top) {
                LCHomeFolderBackdrop(showing: showing, reduced: reduceMotion)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                backdrop
                LCHomeFolderZoom(source: session.source, closing: session.closing, reduced: reduceMotion,
                                 finished: finished, card: folderPages(metrics))
                    .frame(width: metrics.width, height: metrics.height)
                    .offset(y: metrics.top)
                title(metrics)
                    .frame(width: metrics.width * 0.956, height: metrics.titleHeight)
                    .offset(y: metrics.titleY - metrics.titleHeight / 2)
                    .opacity(showing ? 1 : 0)
                    .animation(.linear(duration: reduceMotion ? 0.12 : (showing ? 0.195 : 0.135))
                        .delay(showing && !reduceMotion ? 0.175 : 0), value: showing)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .allowsHitTesting(!session.closing)
            .onAppear {
                appeared = true
                receded = !session.closing
                if session.rename { edit(select: true) }
            }
        }
        .onChange(of: session.closing) { receded = !$0 }
        .onChange(of: drag.editing) { if !$0 { commitName() } }
        .onReceive(drag.flow.$lifted) { if $0 != nil { commitName() } }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { dismissOrCommit() }
    }

    private var backdrop: some View {
        Color.clear
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { dismissOrCommit() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("lc.common.close".loc)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { dismissOrCommit() }
        .accessibilityIdentifier("home.folder.backdrop")
    }

    private func title(_ metrics: LCHomeFolderMetrics) -> some View {
        let fontSize = min(34, max(21, metrics.width * 0.102))
        let w = metrics.width * 0.956
        let h = metrics.titleHeight
        return Group {
            if editing {
                LCHomeNameField(text: $draft, size: fontSize, select: selectName, commit: commitName)
                    .padding(.horizontal, max(36, h * 0.82))
                    .frame(width: w, height: h)
            } else {
                Text(verbatim: folder.name)
                    .font(.system(size: fontSize))
                    .shadow(color: .black.opacity(0.55), radius: 5, y: 1)
                    .lineLimit(1).minimumScaleFactor(0.56)
                    .padding(.horizontal, drag.editing ? 36 : 0)
                    .frame(width: w, height: h)
                    .contentShape(Rectangle())
                    .gesture(LongPressGesture(minimumDuration: LCHomeFolderMotion.titleHold, maximumDistance: 10)
                        .onEnded { _ in
                            if drag.editing { edit(select: true) }
                            else { drag.setEditing(true) }
                        }.exclusively(before:
                            TapGesture().onEnded { if drag.editing { edit() } }))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityRemoveTraits(.isStaticText)
                    .accessibilityAction { edit(select: true) }
                    .accessibilityHint(LCHomeFolderText.rename)
                    .accessibilityIdentifier("home.folder.title")
            }
        }
        .background {
            if drag.editing || editing {
                let shape = RoundedRectangle(cornerRadius: h * 0.24, style: .continuous)
                if style == .glass { LCHomeSurface(style: style, role: .field, shape: shape) }
                else { shape.fill(Color.black.opacity(0.54)) }
            }
        }
        .overlay(alignment: .trailing) {
            if drag.editing || editing {
                Button {
                    if !editing { edit() }
                    draft = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: h * 0.36, weight: .semibold))
                        .foregroundColor(.white.opacity(0.68))
                        .frame(width: max(44, h), height: max(44, h))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("lc.home.clear".loc)
                .accessibilityIdentifier("home.folder.clear")
            }
        }
        .foregroundColor(.white)
        .environment(\.colorScheme, .dark)
    }

    private func grid(_ m: LCHomeFolderMetrics, at i: Int, count: Int) -> some View {
        let items = m.slice(members, page: i)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 0), count: m.columns), spacing: 0) {
            ForEach(items) { item in
                member(item, metrics: m, count: count)
                    .frame(height: m.rowHeight, alignment: .top)
            }
        }
        .padding(.horizontal, m.horizontalPadding)
        .padding(.top, m.verticalPadding)
        .frame(width: m.width, height: m.height, alignment: .top)
        .background(LCHomeDropArea(drag: drag, zone: .folder(folder.id),
            slots: LCHomeSlots(ids: items.map(\.id), columns: m.columns, rowHeight: m.rowHeight,
                               side: m.side, inset: m.horizontalPadding, top: m.verticalPadding, page: i)))
    }

    private func folderPages(_ m: LCHomeFolderMetrics) -> some View {
        let count = LCHomeFolderMotion.pageCount(occupied: m.pages(for: members.count), editing: drag.editing)
        let shape = RoundedRectangle(cornerRadius: min(m.width, m.height) * 0.126, style: .continuous)
        return ZStack {
            if count == 1 {
                grid(m, at: 0, count: 1)
            } else {
                TabView(selection: $page) {
                    ForEach(0..<count, id: \.self) { i in
                        grid(m, at: i, count: count).tag(i)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
            }
        }
        .frame(width: m.width, height: m.height)
        .clipShape(shape)
        .background {
            shape.fill(Color(white: 0.85).opacity(0.26))
                .overlay {
                    LCHomeSurface(style: style, role: .folder, shape: shape)
                        .modifier(LCHomeFolderDetail(session: session, plate: true))
                }
        }
        .overlay(alignment: .bottom) {
            if count > 1 {
                HStack(spacing: 9) {
                    ForEach(0..<count, id: \.self) { i in
                        if count <= 9 || abs(i - page) < 4 {
                            Circle().fill(Color.white.opacity(page == i ? 1 : 0.46)).frame(width: 7, height: 7)
                        }
                    }
                }
                .padding(.bottom, max(7, m.height * 0.04))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(page + 1) / \(count)")
                .allowsHitTesting(false)
            }
        }
        .onChange(of: count) { page = min(page, $0 - 1) }
        .onReceive(drag.flow.$lifted) { lifted in
            if lifted == nil && page >= m.pages(for: members.count) {
                page = m.pages(for: members.count) - 1
            }
        }
        .accessibilityIdentifier("home.folder.pages")
    }

    private func member(_ item: LCHomeItem<LCAppModel>, metrics: LCHomeFolderMetrics, count: Int) -> some View {
        tile(item, metrics.side) { delta in
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.23)) {
                page = max(0, min(page + delta, count - 1))
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func edit(select: Bool = false) {
        guard !editing, !session.closing, !drag.isDragging else { return }
        drag.setEditing(true)
        selectName = select
        draft = folder.name
        editing = true
    }

    private func dismissOrCommit() {
        if editing { commitName() }
        else { session.dismiss() }
    }

    private func commitName() {
        guard editing else { return }
        editing = false
        if draft != folder.name { rename(draft) }
    }
}

// Keep UIKit's selection, marked text and cursor scrolling while the first
// responder is active. The field only exists after a deliberate rename.
private struct LCHomeNameField: UIViewRepresentable {
    @Binding var text: String
    let size: CGFloat
    let select: Bool
    let commit: () -> Void

    final class Field: UITextField, UITextFieldDelegate {
        var update: ((String) -> Void)?
        var finish: (() -> Void)?
        var selectOnEntry = false
        private var didRequestKeyboard = false

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil, !didRequestKeyboard else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.window != nil, self.delegate != nil, !self.didRequestKeyboard else { return }
                self.didRequestKeyboard = self.becomeFirstResponder()
                if self.didRequestKeyboard && self.selectOnEntry { self.selectAll(nil) }
            }
        }

        @objc func changed() { update?(text ?? "") }
        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            textField.resignFirstResponder()
            return true
        }
        func textFieldDidEndEditing(_ textField: UITextField) { finish?() }
    }

    func makeUIView(context: Context) -> Field {
        let field = Field()
        field.delegate = field
        field.selectOnEntry = select
        field.textAlignment = .center
        field.textColor = .white
        field.returnKeyType = .done
        field.autocorrectionType = .no
        field.adjustsFontSizeToFitWidth = true
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.accessibilityIdentifier = "home.folder.nameField"
        field.accessibilityLabel = LCHomeFolderText.rename
        field.addTarget(field, action: #selector(Field.changed), for: .editingChanged)
        return field
    }

    func updateUIView(_ field: Field, context: Context) {
        field.update = { text = $0 }
        field.finish = commit
        if field.font?.pointSize != size { field.font = .systemFont(ofSize: size) }
        field.minimumFontSize = max(13, size * 0.54)
        if field.markedTextRange == nil && field.text != text { field.text = text }
    }

    static func dismantleUIView(_ field: Field, coordinator: ()) {
        field.delegate = nil
        field.update = nil
        field.finish = nil
        field.resignFirstResponder()
    }
}
