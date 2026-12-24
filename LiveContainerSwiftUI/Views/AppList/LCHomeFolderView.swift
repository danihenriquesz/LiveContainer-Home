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
    private let thumbnails = (0..<9).map { _ in UIImageView() }
    var open: ((Bool, UnitPoint) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(white: 0.85, alpha: 0.32)
        layer.cornerCurve = .continuous
        layer.borderWidth = 0.6
        layer.borderColor = UIColor.white.withAlphaComponent(0.26).cgColor
        isAccessibilityElement = true
        accessibilityTraits = .button
        for image in thumbnails {
            image.contentMode = .scaleAspectFill
            image.layer.cornerCurve = .continuous
            image.clipsToBounds = true
            addSubview(image)
        }
        addTarget(self, action: #selector(activate), for: .touchUpInside)
    }
    required init?(coder: NSCoder) { nil }

    func display(_ images: [UIImage?]) {
        for (i, thumb) in thumbnails.enumerated() {
            let image = i < images.count ? images[i] : nil
            if thumb.image !== image { thumb.image = image }
            thumb.isHidden = image == nil
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        layer.cornerRadius = w * 0.224
        let gap = w * 0.045
        let inset = w * 0.095
        let side = (w - inset * 2 - gap * 2) / 3
        let rtl = effectiveUserInterfaceLayoutDirection == .rightToLeft
        for (i, image) in thumbnails.enumerated() {
            let col = rtl ? 2 - (i % 3) : (i % 3)
            image.frame = CGRect(x: inset + CGFloat(col) * (side + gap),
                                 y: inset + CGFloat(i / 3) * (side + gap),
                                 width: side, height: side)
            image.layer.cornerRadius = side * 0.224
        }
    }

    func reveal(editing: Bool) {
        guard site?.owner.isDragging != true, let window else { return }
        let center = convert(CGPoint(x: bounds.midX, y: bounds.midY), to: window)
        let anchor = UnitPoint(x: center.x / max(window.bounds.width, 1),
                               y: center.y / max(window.bounds.height, 1))
        open?(editing, anchor)
    }

    @objc private func activate() { reveal(editing: false) }
    override func accessibilityActivate() -> Bool { activate(); return true }
}

struct LCHomeFolderPreview: UIViewRepresentable {
    let folder: LCHomeFolder
    let members: [LCHomeItem<LCAppModel>]
    let site: LCHomeDragSite
    let pinned: Bool
    let canPin: Bool
    let showDock: Bool
    let open: (Bool, UnitPoint) -> Void
    let ungroup: () -> Void
    let pin: () -> Void
    @ObservedObject private var looks = LCHomeLooks.shared
    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) private var dark = false

    func makeUIView(context: Context) -> LCHomeFolderIcon { LCHomeFolderIcon(frame: .zero) }

    func updateUIView(_ icon: LCHomeFolderIcon, context: Context) {
        icon.site = site
        icon.open = open
        icon.accessibilityLabel = "\(LCHomeFolderText.folder), \(folder.name), \(members.count)"
        icon.accessibilityIdentifier = "home.folder"
        icon.display(members.prefix(9).map { $0.model.homeIcon(dark) })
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

// Blur the full screen independently of the card's expansion and collapse.
struct LCHomeFolderBackdrop: View {
    @Environment(\.accessibilityReduceTransparency) private var opaque
    var body: some View {
        ZStack {
            if opaque { Color(white: 0.16) }
            else {
                Rectangle().fill(.ultraThinMaterial)
                Color.black.opacity(0.07)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

struct LCHomeFolderPanel<Tile: View>: View {
    let folder: LCHomeFolder
    let members: [LCHomeItem<LCAppModel>]
    @ObservedObject var drag: LCHomeDrag
    let style: LCHomeLauncherStyle
    let startEditing: Bool
    let close: () -> Void
    let rename: (String) -> Void
    let tile: (LCHomeItem<LCAppModel>, CGFloat, @escaping (Int) -> Void) -> Tile
    @State private var page = 0
    @State private var draft = ""
    @State private var editing = false
    @State private var appeared = false
    @FocusState private var focus: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let metrics = LCHomeFolderMetrics(size: proxy.size, safeTop: proxy.safeAreaInsets.top,
                                              safeBottom: proxy.safeAreaInsets.bottom)
            ZStack(alignment: .top) {
                backdrop
                ZStack(alignment: .top) {
                    folderPages(metrics)
                        .offset(y: metrics.top)
                    title(metrics)
                        .opacity(appeared ? 1 : 0)
                        .offset(y: metrics.titleY - metrics.titleHeight / 2)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .onAppear {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15).delay(0.13)) { appeared = true }
                if startEditing { edit() }
            }
        }
        .onChange(of: drag.editing) { if !$0 { commitName() } }
        .onReceive(drag.flow.$lifted) { if $0 != nil { commitName() } }
        .onChange(of: focus) { focused in
            if !focused && editing { commitName() }
        }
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
        let font = Font.system(size: min(32, max(21, metrics.width * 0.082)), weight: .regular)
        let w = metrics.width * 0.956
        let h = metrics.titleHeight
        return Group {
            if editing {
                TextField(LCHomeFolderText.folder, text: $draft)
                    .focused($focus)
                    .textFieldStyle(.plain)
                    .font(font)
                    .multilineTextAlignment(.center)
                    .submitLabel(.done)
                    .disableAutocorrection(true)
                    .padding(.horizontal, max(36, h * 0.82))
                    .frame(width: w, height: h)
                    .onSubmit(commitName)
                    .onAppear { focus = true }
                    .accessibilityIdentifier("home.folder.nameField")
            } else {
                Button(action: edit) {
                    Text(verbatim: folder.name)
                        .font(font)
                        .shadow(color: .black.opacity(0.55), radius: 5, y: 1)
                        .lineLimit(1).minimumScaleFactor(0.56)
                        .padding(.horizontal, drag.editing ? 36 : 0)
                        .frame(width: w, height: h)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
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
                    focus = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: h * 0.36, weight: .semibold))
                        .foregroundColor(.white.opacity(0.68))
                        .frame(width: max(44, h), height: max(44, h))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("lc.home.clear".loc)
            }
        }
        .foregroundColor(.white)
        .environment(\.colorScheme, .dark)
    }

    private func folderPages(_ m: LCHomeFolderMetrics) -> some View {
        let count = m.pages(for: members.count)
        let shape = RoundedRectangle(cornerRadius: min(m.width, m.height) * 0.126, style: .continuous)
        return TabView(selection: $page) {
            ForEach(0..<count, id: \.self) { i in
                let items = m.slice(members, page: i)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 0), count: m.columns), spacing: 0) {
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
                .tag(i)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .frame(width: m.width, height: m.height)
        .clipShape(shape)
        .background { LCHomeSurface(style: style, role: .folder, shape: shape) }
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

    private func edit() {
        drag.setEditing(true)
        draft = folder.name
        editing = true
    }

    private func dismissOrCommit() {
        if editing { commitName() }
        else { close() }
    }

    private func commitName() {
        guard editing else { return }
        editing = false
        focus = false
        if draft != folder.name { rename(draft) }
    }
}
