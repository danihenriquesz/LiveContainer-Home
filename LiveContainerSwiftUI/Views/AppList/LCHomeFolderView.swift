// LiveContainer Home • Folder presentation. The app tiles inside reuse the
// normal launcher controllers, including authentication and container menus.
import SwiftUI
import UIKit

enum LCHomeFolderText {
    private final class Resources {}
    private static func label(_ key: String, _ fallback: String) -> String {
        Bundle(for: Resources.self).localizedString(forKey: key, value: fallback, table: "HomeFolders")
    }
    static let folder = label("folder", "Folder")
    static let rename = label("rename", "Rename folder")
    static let remove = label("remove", "Remove from Folder")
    static let dissolve = label("dissolve", "Ungroup apps")
    static let done = label("done", "Done")
    static let outside = label("outside", "Drag an app outside the folder to take it out.")
    static let newFolder = label("newFolder", "New folder")
}

struct LCHomeFolderPreview: View {
    let members: [LCHomeItem<LCAppModel>]
    let size: CGFloat
    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) private var dark = false

    var body: some View {
        let inset = size * 0.095
        let gap = size * 0.045
        let side = (size - 2 * inset - 2 * gap) / 3
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: size * 0.224, style: .continuous)
                .fill(.regularMaterial)
                .overlay(RoundedRectangle(cornerRadius: size * 0.224, style: .continuous)
                    .strokeBorder(.white.opacity(0.35), lineWidth: 0.75))
            ForEach(Array(members.prefix(9).enumerated()), id: \.element.id) { index, app in
                Image(uiImage: app.model.appInfo.iconIsDarkIcon(dark) ?? UIImage(systemName: "app.fill")!)
                    .resizable()
                    .frame(width: side, height: side)
                    .clipShape(RoundedRectangle(cornerRadius: side * 0.23, style: .continuous))
                    .offset(x: inset + CGFloat(index % 3) * (side + gap),
                            y: inset + CGFloat(index / 3) * (side + gap))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct LCHomeFolderPanel<Tile: View>: View {
    let folder: LCHomeFolder
    let members: [LCHomeItem<LCAppModel>]
    let drag: LCHomeDrag
    let pinned: Bool
    let canPin: Bool
    let showDock: Bool
    let close: () -> Void
    let rename: (String) -> Void
    let ungroup: () -> Void
    let pin: () -> Void
    let takeOut: (String) -> Void
    let tile: (LCHomeItem<LCAppModel>, CGFloat) -> Tile
    @State private var draft = ""
    @State private var editing = false
    @FocusState private var focus: Bool

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 380
            let width = min(390, max(0, proxy.size.width - 56))
            let columns = width < 255 ? 2 : 3
            let side = max(44, min(64, (width - 32) / CGFloat(columns) - 12))
            let rows = min(3, (members.count + columns - 1) / columns)
            ZStack {
                Color.black.opacity(0.42).ignoresSafeArea()
                    .overlay(LCHomeDropSurface(drag: drag, outsideFolder: folder.id,
                        label: "lc.common.close".loc, tap: close, receive: takeOut))
                VStack(spacing: compact ? 6 : 14) {
                    header
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 0),
                                                count: columns), spacing: 12) {
                            ForEach(members) { item in
                                tile(item, side).frame(height: side + 24, alignment: .top)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                    }
                    .frame(height: min(CGFloat(rows) * (side + 36), max(64, proxy.size.height - (compact ? 100 : 175))))
                    if !compact {
                        Text(LCHomeFolderText.outside)
                            .font(.footnote).foregroundColor(.white.opacity(0.84))
                            .multilineTextAlignment(.center).padding(.horizontal, 16)
                    }
                }
                .padding(.top, 10)
                .padding(.bottom, compact ? 8 : 18)
                .frame(width: width)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .strokeBorder(.white.opacity(0.25), lineWidth: 0.75).allowsHitTesting(false))
                .contentShape(Rectangle())
                .onTapGesture { if editing { commitName() } }
                .environment(\.colorScheme, .dark)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityAction(.escape, close)
    }

    private var header: some View {
        HStack(spacing: 8) {
            if editing {
                TextField(LCHomeFolderText.folder, text: $draft)
                    .focused($focus)
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(.done)
                    .onSubmit(commitName)
                    .onAppear { focus = true }
                Button(LCHomeFolderText.done, action: commitName)
            } else {
                Menu {
                    Button(action: edit) { Label(LCHomeFolderText.rename, systemImage: "pencil") }
                    if showDock {
                        Button(action: pin) {
                            Label(pinned ? "lc.home.unpin".loc : "lc.home.pin".loc,
                                  systemImage: pinned ? "pin.slash" : "pin")
                        }.disabled(!canPin)
                    }
                    Button(action: ungroup) {
                        Label(LCHomeFolderText.dissolve, systemImage: "square.grid.2x2")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
                }.accessibilityLabel("lc.home.more".loc)
                Button(action: edit) {
                    Text(verbatim: folder.name).font(.headline).lineLimit(1).minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }.accessibilityHint(LCHomeFolderText.rename)
                Button(action: close) {
                    Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44)
                }.accessibilityLabel("lc.common.close".loc)
            }
        }
        .foregroundColor(.white)
        .font(.title3)
        .padding(.horizontal, 12)
    }

    private func edit() {
        draft = folder.name
        editing = true
    }

    private func commitName() {
        focus = false
        editing = false
        rename(draft)
    }
}
