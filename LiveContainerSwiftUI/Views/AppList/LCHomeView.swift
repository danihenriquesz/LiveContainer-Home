// LiveContainer Home • 2026-12-17
import SwiftUI

enum LCHomeAction {
    case list, installFile, installURL, web, organize, help, sideStore, multitasking
    case tab(LCTabIdentifier)
}

struct LCHomeChrome: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 16.0, *) {
            content.toolbar(.hidden, for: .tabBar)
        } else {
            // SwiftUI 3 has no per-screen tab bar visibility API.
            content
        }
    }
}

private enum LCHomeShortcut: String, CaseIterable {
    case sources, style, list, settings

    var symbol: String {
        switch self {
        case .sources: return "books.vertical.fill"
        case .style: return "paintpalette.fill"
        case .list: return "list.bullet"
        case .settings: return "gearshape.fill"
        }
    }
    var colors: [Color] {
        switch self {
        case .sources: return [.mint, .teal]
        case .style: return [.pink, .indigo]
        case .list: return [.cyan, .blue]
        case .settings: return [Color(white: 0.65), Color(white: 0.26)]
        }
    }
    var title: String { "lc.home.\(rawValue)".loc }
}

struct LCHomeView: View {
    let delegate: LCAppBannerDelegate
    let installing: Bool
    let progress: Float
    let perform: (LCHomeAction) -> Void

    @EnvironmentObject private var shared: SharedModel
    @EnvironmentObject private var sorter: LCAppSortManager
    @StateObject private var photo = LCHomePhotoStore()
    @AppStorage("LCHomeTheme") private var theme: LCHomeTheme = .tide
    @AppStorage("LCHomeDim") private var dim = 0.14
    @AppStorage("LCHomeNames") private var names = true
    @AppStorage("LCHomeLarge") private var large = false
    @AppStorage("LCHomePins") private var pins = "[]"
    @AppStorage("LCHomeFolders.v1") private var folders = "[]"
    @State private var openFolder: String?
    @StateObject private var drag = LCHomeDrag()
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var styleOpen = false
    @AppStorage("LCHomeShowDock") private var showDock = true
    @State private var page = 0
    @State private var searching = false
    @State private var query = ""
    @FocusState private var focus: Bool

    private var primary: Bool { shared.multiLCStatus != 2 }

    var body: some View {
        // Only the classic list handles hidden apps and its existing unlock flow.
        let apps = LCHomeContent(sorter.sortedApps, saved: pins, query: query, searching: searching, showDock: showDock,
            folders: folders, visibleID: { app in
                guard !app.uiIsHidden, !app.appInfo.isHidden else { return nil }
                let key = sorter.getUniqueIdentifier(for: app) ?? app.appInfo.relativeBundlePath ?? app.bundleIdentifier
                return (app.uiIsShared ? "shared/" : "local/") + key
            },
            matches: { app, term in
                app.displayName.localizedStandardContains(term) || app.bundleIdentifier.localizedStandardContains(term)
            })
        return GeometryReader { proxy in
            let compact = proxy.size.height < 440
            let margin: CGFloat = proxy.size.width >= 700 ? 34 : 12
            VStack(spacing: compact ? 4 : 10) {
                if installing { installStatus }
                GeometryReader { space in
                    let layout = LCHomeLayout(width: space.size.width - 2 * margin, height: space.size.height,
                                              large: large, names: names || searching)
                    if apps.visible.isEmpty && !searching {
                        welcome(compact: compact)
                    } else if apps.grid.isEmpty && searching {
                        Text("lc.home.none".loc)
                            .font(.headline)
                            .foregroundColor(.white)
                            .shadow(radius: 3)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        pages(apps, layout: layout, margin: margin, height: space.size.height)
                    }
                }
                if searching {
                    searchField
                } else {
                    controls
                    if showDock { dock(apps, width: proxy.size.width, compact: compact) }
                }
            }
            .padding(.top, compact ? 4 : 16)
            .padding(.bottom, compact ? 4 : 8)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .background(LCHomeWallpaper(theme: theme, image: photo.image, dim: dim).ignoresSafeArea())
        .allowsHitTesting(openFolder == nil)
        .accessibilityHidden(openFolder != nil)
        .overlay {
            if let id = openFolder, case let .folder(folder, members)? = apps.groups[id] {
                folderPanel(folder, members: members, apps: apps)
                    .id(id).transition(.opacity.combined(with: .scale(scale: reduceMotion ? 1 : 0.96)))
            }
        }
        .onChange(of: phase) { phase in
            if phase != .active { drag.cancel() }
            if phase == .background { photo.releasePreview() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            if phase != .active || theme != .photo { photo.releasePreview() }
        }
        .onDisappear { drag.cancel() }
        .sheet(isPresented: $styleOpen) {
            LCHomeStyleSheet(photo: photo, theme: $theme, dim: $dim, names: $names, large: $large, showDock: $showDock)
        }
        .task(id: phase == .active && (theme == .photo || styleOpen)) {
            if phase == .active && (theme == .photo || styleOpen) { await photo.loadIfNeeded() }
        }
        .onChange(of: query) { _ in page = 0 }
        .onChange(of: showDock) { _ in page = 0 }
        .onChange(of: apps.visible.map(\.id)) { _ in
            if let id = openFolder, apps.groups[id] == nil { openFolder = nil }
            if !apps.visible.isEmpty { save(apps.placement) }
        }
        .onChange(of: shared.selectedTab) { tab in
            if tab != .apps { openFolder = nil; closeSearch() }
        }
    }

    private func pages(_ apps: LCHomeContent<LCAppModel>, layout: LCHomeLayout, margin: CGFloat, height: CGFloat) -> some View {
        let count = layout.pages(for: apps.grid.count)
        let columns = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 0), count: layout.columns)
        return TabView(selection: $page) {
            ForEach(0..<count, id: \.self) { i in
                let tiles = LazyVGrid(columns: columns, alignment: .center, spacing: 0) {
                    ForEach(layout.slice(apps.grid, page: i)) { app in
                        tile(app, apps: apps, size: layout.icon, showName: names || searching, pages: count)
                            .frame(height: layout.rowHeight, alignment: .top)
                    }
                }
                .padding(.horizontal, margin)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                Group {
                    if height < layout.rowHeight {
                        ScrollView { tiles }
                    } else {
                        tiles
                    }
                }
                .tag(i)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .overlay(alignment: .bottom) {
            if count > 1 {
                pageMarker(page: min(page, count - 1), count: count)
                    .offset(y: 8)
                    .allowsHitTesting(false)
            }
        }
        .onChange(of: count) { newCount in page = min(page, newCount - 1) }
        .onChange(of: layout.capacity) { _ in page = 0 }
    }

    @ViewBuilder private func pageMarker(page: Int, count: Int) -> some View {
        if count <= 9 {
            HStack(spacing: 6) {
                ForEach(0..<count, id: \.self) { index in
                    Circle().fill(Color.white.opacity(page == index ? 1 : 0.42)).frame(width: 6, height: 6)
                }
            }
            .shadow(radius: 2)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(page + 1) / \(count)")
        } else {
            Text("\(page + 1) / \(count)").font(.caption2.weight(.semibold))
                .foregroundColor(.white).shadow(radius: 2)
        }
    }

    private typealias Content = LCHomeContent<LCAppModel>
    private typealias Item = LCHomeItem<LCAppModel>

    private func save(_ value: LCHomePlacement) {
        let savedPins = LCHomeDock.encode(value.pins)
        let savedFolders = value.encoded
        if folders != savedFolders { folders = savedFolders }
        if pins != savedPins { pins = savedPins }
        if let id = openFolder, !value.folders.contains(where: { $0.id == id }) {
            openFolder = nil
        }
    }

    private func change(_ apps: Content, _ edit: (inout LCHomePlacement) -> Void) {
        var next = LCHomePlacement(visible: Set(apps.visible.map(\.id)), savedFolders: folders, savedPins: pins)
        edit(&next)
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { save(next) }
    }

    private func drop(_ source: String, on target: String, apps: Content) {
        guard !searching, openFolder == nil else { return }
        change(apps) { state in
            let names = Set(state.folders.map(\.name))
            let base = LCHomeFolderText.newFolder
            var candidate = base
            var n = 1
            while names.contains(candidate) {
                n += 1
                candidate = "\(base) \(n)"
            }
            state.group(source, onto: target, defaultName: candidate)
        }
    }

    @ViewBuilder private func tile(_ entry: Content.Tile, apps: Content, size: CGFloat,
                                   showName: Bool, pages: Int = 1) -> some View {
        switch entry {
        case .app(let item):
            appTile(item, apps: apps, size: size, showName: showName, pages: pages)
        case .folder(let folder, let members):
            VStack(spacing: 5) {
                LCHomeFolderPreview(members: members, size: size)
                    .shadow(color: .black.opacity(0.17), radius: 4, y: 2)
                    .overlay(LCHomeDropSurface(drag: drag, label: "\(LCHomeFolderText.folder), \(folder.name), \(members.count)",
                        tap: {
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) { openFolder = folder.id }
                        }, receive: { source in drop(source, on: folder.id, apps: apps) }))
                if showName { caption(folder.name) }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func appTile(_ app: Item, apps: Content, size: CGFloat, showName: Bool,
                         pages: Int = 1, inside: String? = nil) -> some View {
        let pinned = apps.pins.contains(app.id)
        let site = LCHomeDragSite(owner: drag, app: app.id, folder: inside, turnPage: { step in
            guard pages > 1, !searching, openFolder == nil else { return }
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.24)) {
                page = max(0, min(pages - 1, page + step))
            }
        }, receive: { source in drop(source, on: app.id, apps: apps) })
        let remove: (() -> Void)? = apps.placement.containing(app.id) == nil ? nil : {
            change(apps) { $0.takeOut(app.id) }
        }
        let pin = LCHomePin(showDock: showDock, pinned: pinned,
                            enabled: pinned || apps.pins.count < LCHomeDock.limit,
                            site: searching ? nil : site, takeOut: remove) {
            change(apps) { $0.togglePin(app.id) }
        }
        return VStack(spacing: 5) {
            LCAppBanner(appModel: app.model, delegate: delegate, homePin: pin)
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.17), radius: 4, y: 2)
            if showName { caption(app.model.displayName) }
        }
        .frame(maxWidth: .infinity)
    }

    private func folderPanel(_ folder: LCHomeFolder, members: [Item], apps: Content) -> some View {
        let pinned = apps.pins.contains(folder.id)
        return LCHomeFolderPanel(folder: folder, members: members, drag: drag,
            pinned: pinned, canPin: pinned || apps.pins.count < LCHomeDock.limit, showDock: showDock,
            close: { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) { openFolder = nil } },
            rename: { name in change(apps) { $0.rename(folder.id, to: name) } },
            ungroup: { change(apps) { $0.dissolve(folder.id) } },
            pin: { change(apps) { $0.togglePin(folder.id) } },
            takeOut: { app in
                guard openFolder == folder.id, folder.members.contains(app) else { return }
                change(apps) { $0.takeOut(app) }
                openFolder = nil
            }, tile: { item, size in
                appTile(item, apps: apps, size: size, showName: true, inside: folder.id)
            })
    }

    private func caption(_ title: String) -> some View {
        Text(verbatim: title)
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(.white)
            .shadow(color: .black.opacity(0.82), radius: 2, y: 1)
            .lineLimit(1)
            .minimumScaleFactor(0.82)
            .padding(.horizontal, 2)
            .accessibilityHidden(true)
    }

    private func dock(_ apps: LCHomeContent<LCAppModel>, width: CGFloat, compact: Bool) -> some View {
        let slots = LCHomeShortcut.allCases.filter { primary || $0 != .sources }
        let remaining = max(0, LCHomeDock.limit - apps.dock.count)
        let dockWidth = min(460, max(0, width - 24))
        let size = max(44, min(compact ? 46 : 60, floor((dockWidth - 24) / 4) - 7))
        let titles = names && !compact
        return HStack(alignment: .top, spacing: 0) {
            ForEach(apps.dock) { app in
                tile(app, apps: apps, size: size, showName: titles)
            }
            ForEach(Array(slots.suffix(remaining)), id: \.self) { shortcut in
                Button {
                    switch shortcut {
                    case .sources: perform(.tab(.sources))
                    case .style: styleOpen = true
                    case .list: perform(.list)
                    case .settings: perform(.tab(.settings))
                    }
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: shortcut.symbol)
                            .font(.system(size: size * 0.49, weight: .medium))
                            .foregroundColor(.white)
                            .frame(width: size, height: size)
                            .background(LinearGradient(colors: shortcut.colors, startPoint: .top, endPoint: .bottom))
                            .clipShape(RoundedRectangle(cornerRadius: size * 0.224, style: .continuous))
                            .shadow(color: .black.opacity(0.16), radius: 4, y: 2)
                        if titles { caption(shortcut.title) }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(shortcut.title)
                .accessibilityIdentifier("home.\(shortcut.rawValue)")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, compact ? 7 : 12)
        .frame(width: dockWidth)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: compact ? 23 : 32, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: compact ? 23 : 32, style: .continuous)
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
        }
    }

    private var installStatus: some View {
        VStack(spacing: 5) {
            Text("lc.appList.installation".loc).font(.caption.weight(.medium))
            ProgressView(value: max(0, min(progress, 1))).tint(.white)
        }
        .foregroundColor(.white)
        .padding(.horizontal, 22)
        .frame(maxWidth: 450)
    }

    private func welcome(compact: Bool) -> some View {
        VStack(spacing: compact ? 7 : 16) {
            if !compact {
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: 36, weight: .medium))
                    .accessibilityHidden(true)
            }
            Text("lc.home.welcome".loc).font(.title2.bold())
            Text(primary ? "lc.home.start".loc : "lc.appList.convertToSharedToShowInLC2".loc)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            if primary && !installing {
                Menu {
                    addOptions
                } label: {
                    Label("lc.home.add".loc, systemImage: "plus")
                        .font(.headline)
                        .padding(.horizontal, 20)
                        .frame(minHeight: 44)
                        .foregroundColor(Color(red: 0.06, green: 0.2, blue: 0.42))
                        .background(Color.white, in: Capsule())
                }
                .accessibilityIdentifier("home.firstApp")
            }
        }
        .multilineTextAlignment(.center)
        .foregroundColor(.white)
        .padding(.horizontal, 24)
        .padding(.vertical, compact ? 8 : 26)
        .frame(maxWidth: 330)
        .background(Color.black.opacity(0.26), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .padding(.horizontal, 22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var controls: some View {
        HStack(spacing: 14) {
            if primary {
                Menu {
                    addOptions
                } label: {
                    circle("plus")
                }
                .disabled(installing)
                .accessibilityLabel("lc.home.add".loc)
                .accessibilityIdentifier("home.add")
            }
            Button {
                page = 0
                searching = true
            } label: {
                Label("lc.home.search".loc, systemImage: "magnifyingglass")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 15)
                    .frame(height: 36)
                    .background(Color.black.opacity(0.32), in: Capsule())
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("home.search")
            Menu {
                options
            } label: {
                circle("ellipsis")
            }
            .accessibilityLabel("lc.home.more".loc)
            .accessibilityIdentifier("home.more")
        }
        .foregroundColor(.white)
        .buttonStyle(.plain)
    }

    private func circle(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .semibold))
            .frame(width: 36, height: 36)
            .background(Color.black.opacity(0.32), in: Circle())
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    @ViewBuilder private var addOptions: some View {
        Button { perform(.installFile) } label: {
            Label("lc.home.file".loc, systemImage: "doc.badge.plus")
        }
        Button { perform(.installURL) } label: {
            Label("lc.home.url".loc, systemImage: "link.badge.plus")
        }
        Button { perform(.tab(.sources)) } label: {
            Label("lc.home.sources".loc, systemImage: "books.vertical")
        }
    }

    @ViewBuilder private var options: some View {
        Button { perform(.list) } label: {
            Label("lc.home.library".loc, systemImage: "list.bullet")
        }
        Button { styleOpen = true } label: {
            Label("lc.home.style".loc, systemImage: "paintpalette")
        }
        Button { perform(.organize) } label: {
            Label("lc.home.arrange".loc, systemImage: "arrow.up.arrow.down")
        }
        Divider()
        if #available(iOS 16.1, *) {
            Button { perform(.multitasking) } label: {
                Label("lc.appBanner.multitask".loc, systemImage: "macwindow.on.rectangle")
            }
        }
        Button { perform(.tab(.settings)) } label: {
            Label("lc.home.settings".loc, systemImage: "gearshape")
        }
        if UserDefaults.sideStoreExist() {
            Button { perform(.sideStore) } label: {
                Label("SideStore", systemImage: "bag")
            }
        }
        Menu {
            Button { perform(.web) } label: {
                Label("lc.appList.openLink".loc, systemImage: "link")
            }
            if primary {
                Button { perform(.tab(.sources)) } label: {
                    Label("lc.home.sources".loc, systemImage: "books.vertical")
                }
                Button { perform(.tab(.tweaks)) } label: {
                    Label("lc.tabView.tweaks".loc, systemImage: "wrench.and.screwdriver")
                }
            }
            Button { perform(.help) } label: {
                Label("lc.home.help".loc, systemImage: "questionmark.circle")
            }
        } label: {
            Label("lc.home.tools".loc, systemImage: "wrench.and.screwdriver")
        }
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
            TextField("lc.home.search".loc, text: $query)
                .focused($focus)
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
                .submitLabel(.search)
                .onSubmit { focus = false }
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .frame(width: 36, height: 44)
                    .accessibilityLabel("lc.home.clear".loc)
            }
            Button("lc.common.cancel".loc) { closeSearch() }
                .frame(minHeight: 44)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: 550)
        .background(.regularMaterial, in: Capsule())
        .padding(.horizontal, 14)
        .onAppear { focus = true }
    }

    private func closeSearch() {
        focus = false
        searching = false
        query = ""
        page = 0
    }
}
