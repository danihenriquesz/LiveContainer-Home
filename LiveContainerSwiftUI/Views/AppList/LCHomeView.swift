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

enum LCHomeShortcut: String, CaseIterable {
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

// Read the v1 keys from the first folder build. Keep decoded values in memory
// so typing, paging, animation and drag updates do not reparse any JSON.
private final class LCHomeBoard: ObservableObject {
    @Published private(set) var saved: LCHomeSavedLayout
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        saved = .init(folders: defaults.string(forKey: "LCHomeFolders.v1") ?? "[]",
                      pins: defaults.string(forKey: "LCHomePins") ?? "[]",
                      order: defaults.string(forKey: "LCHomeOrder.v1") ?? "[]")
    }

    func save(_ value: LCHomeSavedLayout, sorter: LCAppSortManager) {
        guard saved != value else { return }
        let old = saved
        saved = value
        if old.pins != value.pins { defaults.set(LCHomeDock.encode(value.pins), forKey: "LCHomePins") }
        if old.folders != value.folders, let data = try? JSONEncoder().encode(value.folders) {
            defaults.set(String(decoding: data, as: UTF8.self), forKey: "LCHomeFolders.v1")
        }
        if old.order != value.order, let data = try? JSONEncoder().encode(value.order) {
            defaults.set(String(decoding: data, as: UTF8.self), forKey: "LCHomeOrder.v1")
            defaults.set(sorter.appSortType.rawValue, forKey: "LCHomeOrder.sort")
            defaults.set(sorter.appSortType == .custom ? sorter.customSortOrder : [], forKey: "LCHomeOrder.custom")
        }
    }

    // Explicit choices under Organize Apps still take precedence over a prior drag.
    func checkSort(_ sorter: LCAppSortManager) {
        guard !saved.order.isEmpty else { return }
        if defaults.string(forKey: "LCHomeOrder.sort") != sorter.appSortType.rawValue ||
            (sorter.appSortType == .custom && defaults.stringArray(forKey: "LCHomeOrder.custom") != sorter.customSortOrder) {
            var next = saved
            next.order = []
            save(next, sorter: sorter)
        }
    }
}

struct LCHomeView: View {
    let delegate: LCAppBannerDelegate
    let installing: Bool
    let progress: Float
    let perform: (LCHomeAction) -> Void

    @EnvironmentObject private var shared: SharedModel
    @EnvironmentObject private var sorter: LCAppSortManager
    @ObservedObject private var looks = LCHomeLooks.shared
    @StateObject private var photo = LCHomePhotoStore()
    @AppStorage("LCHomeTheme") private var theme: LCHomeTheme = .tide
    @AppStorage("LCHomeDim") private var dim = 0.14
    @AppStorage("LCHomeNames") private var names = true
    @AppStorage("LCHomeLarge") private var large = false
    @StateObject private var board = LCHomeBoard()
    @State private var anchor: UnitPoint = .center
    @State private var folderSide: CGFloat = 62
    @State private var editOnOpen = false
    @State private var ungroup: LCHomeFolder?
    @State private var previousCapacity = 0
    @State private var openFolder: String?
    @StateObject private var drag = LCHomeDrag()
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var styleOpen = false
    @AppStorage("LCHomeShowDock") private var showDock = true
    @AppStorage("LCHomeLauncherStyle") private var style: LCHomeLauncherStyle = .classic
    @State private var activity = LCHomePageActivity()
    // Keep an unobserved, stable reference here. Only the native pages and
    // page control subscribe to selection changes. The wallpaper, dock and
    // LCHomeContent (including the full app list) are independent of them.
    @State private var selection = LCHomeSelection()
    private var page: Int {
        get { selection.page }
        nonmutating set { selection.page = newValue }
    }
    @State private var pageBeforeSearch = 0
    @State private var searching = false
    @State private var query = ""
    @FocusState private var focus: Bool

    private var primary: Bool { shared.multiLCStatus != 2 }

    var body: some View {
        // Only the classic list handles hidden apps and its existing unlock flow.
        let apps = LCHomeContent(sorter.sortedApps, layout: board.saved, query: query, searching: searching, showDock: showDock,
            visibleID: { app in
                guard !app.uiIsHidden, !app.appInfo.isHidden else { return nil }
                let key = sorter.getUniqueIdentifier(for: app) ?? app.appInfo.relativeBundlePath ?? app.bundleIdentifier
                return (app.uiIsShared ? "shared/" : "local/") + key
            },
            matches: { app, term in
                app.matchesHomeSearch(term)
            })
        let wallpaper = LCHomeWallpaper(theme: theme, image: photo.image, dim: dim)
        return GeometryReader { proxy in
            let compact = proxy.size.height < 440
            let metrics = LCHomeDockMetrics(width: proxy.size.width,
                                            safeBottom: proxy.safeAreaInsets.bottom, compact: compact, style: style)
            VStack(spacing: compact ? 4 : 10) {
                if installing { installStatus }
                GeometryReader { space in
                    launcher(apps, size: space.size, dockMetrics: metrics, compact: compact,
                             topControls: proxy.size.height > 740 && proxy.safeAreaInsets.top >= 40)
                }
                if searching { searchField }
            }
            .padding(.top, compact ? 4 : (proxy.size.height > 740 ? 24 : 16))
            .padding(.bottom, !searching && showDock ? metrics.bottomPadding : (compact ? 4 : 8))
            .frame(width: proxy.size.width, height: proxy.size.height)
            .overlay(alignment: .top) {
                if drag.editing && !searching && openFolder == nil &&
                    proxy.size.height > 740 && proxy.safeAreaInsets.top >= 40 {
                    // Keep the tap center below the status-bar hit region.
                    // The grid starts 24 pt below this safe-area boundary.
                    editBar.offset(y: -8)
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
                }
            }
            .environment(\.homeGlassCanvas, style == .glass ? LCHomeGlassCanvas(wallpaper, in: proxy, fullBleed: true) : nil)
        }
        .background(wallpaper.ignoresSafeArea())
        .allowsHitTesting(openFolder == nil)
        .accessibilityHidden(openFolder != nil)
        .overlay {
            GeometryReader { proxy in
                if let id = openFolder, case let .folder(folder, members)? = apps.groups[id] {
                    LCHomeFolderBackdrop()
                        .allowsHitTesting(false)
                        .transition(.opacity)
                    folderPanel(folder, members: members, apps: apps)
                        .id(id).transition(folderTransition(in: proxy))
                }
            }
            .allowsHitTesting(openFolder != nil)
        }
        // Keep the entire launcher in the same coordinate system while naming
        // a folder. Search alone follows the on-screen keyboard.
        .ignoresSafeArea(.keyboard, edges: searching ? [] : .bottom)
        .onAppear { board.checkSort(sorter) }
        .alert(LCHomeFolderText.dissolve, isPresented: Binding(
            get: { ungroup != nil }, set: { if !$0 { ungroup = nil } }
        ), presenting: ungroup) { folder in
            Button(LCHomeFolderText.dissolve) { change(apps) { $0.dissolve(folder.id) } }
            Button("lc.common.cancel".loc, role: .cancel) {}
        } message: { folder in
            Text(verbatim: folder.name + "\n" + LCHomeFolderText.keepApps)
        }
        .onChange(of: sorter.appSortType) { _ in board.checkSort(sorter) }
        .onChange(of: sorter.customSortOrder) { _ in board.checkSort(sorter) }
        .onChange(of: phase) { phase in
            if phase != .active { drag.cancel() }
            if phase == .background { drag.setEditing(false) }
            // iOS snapshots the launcher on suspension. Keep the selected
            // image intact for that snapshot and the first frame on resume.
            if phase == .background && theme != .photo { photo.reduceMemory() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            if phase != .active || theme != .photo { photo.reduceMemory() }
        }
        .onDisappear { drag.cancel(); drag.setEditing(false) }
        .sheet(isPresented: $styleOpen) {
            LCHomeStyleSheet(photo: photo, theme: $theme, dim: $dim, names: $names, large: $large, showDock: $showDock, style: $style)
        }
        .task(id: phase == .active && (theme == .photo || styleOpen)) {
            if phase == .active && (theme == .photo || styleOpen) { await photo.loadIfNeeded() }
        }
        .onChange(of: styleOpen) { if $0 { activity.reset() } }
        .onChange(of: openFolder) { if $0 != nil { activity.reset() } }
        .onChange(of: query) { _ in if searching { page = 0 } }
        .onChange(of: showDock) { _ in page = 0 }
        .onChange(of: apps.visible.map(\.id)) { _ in
            if let id = openFolder, apps.groups[id] == nil { openFolder = nil }
            if !apps.visible.isEmpty { board.save(apps.placement.saved, sorter: sorter) }
        }
        .onChange(of: shared.selectedTab) { tab in
            if tab != .apps { drag.setEditing(false); openFolder = nil; closeSearch() }
        }
    }

    private var editBar: some View {
        HStack {
            Menu {
                Button { drag.setEditing(false); styleOpen = true } label: {
                    Label(LCHomeShortcut.style.title, systemImage: LCHomeShortcut.style.symbol)
                }
                Button { drag.setEditing(false); perform(.organize) } label: {
                    Label("lc.home.arrange".loc, systemImage: "square.grid.2x2")
                }
            } label: { editLabel(LCHomeFolderText.edit) }
            .accessibilityIdentifier("home.edit")
            Spacer()
            Button { drag.setEditing(false) } label: { editLabel(LCHomeFolderText.done) }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home.done")
        }
        .padding(.horizontal, 22)
    }

    private func editLabel(_ label: String) -> some View {
        Text(verbatim: label).font(.system(size: 14, weight: .semibold))
            .foregroundColor(darkInk ? .black : .white)
            .padding(.horizontal, 15).frame(height: 24)
            .background { LCHomeSurface(style: style, role: .field, shape: Capsule(), darkInk: darkInk)
                .environment(\.colorScheme, darkInk ? .light : .dark) }
            .padding(.bottom, 5)
            .contentShape(Rectangle())
    }

    private func launcher(_ apps: Content, size: CGSize, dockMetrics: LCHomeDockMetrics, compact: Bool, topControls: Bool) -> some View {
        let margin = dockMetrics.gridMargin(screenWidth: size.width)
        let gap = showDock ? dockMetrics.gap : (compact ? 3 : 8)
        let footer: CGFloat = searching ? 0 : (44 + gap + (showDock ? dockMetrics.height + gap : 0))
        let height = max(0, size.height - footer)
        let layout = LCHomeLayout(width: size.width - 2 * margin, height: height,
                                  large: large, names: names || searching)
        let plan = LCHomePages(layout: layout, apps: apps.grid.count, primary: primary, searching: searching)
        return VStack(spacing: gap) {
            if apps.grid.isEmpty && searching {
                Text("lc.home.none".loc)
                    .font(.headline)
                    .foregroundColor(.white)
                    .shadow(radius: 3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                pages(apps, layout: layout, plan: plan, margin: margin, width: size.width, height: height)
                    .frame(height: height)
                    .overlay {
                        if apps.visible.isEmpty && !searching && height > layout.rowHeight + 112 {
                            welcome(compact: compact || height < 400)
                                .padding(.top, layout.rowHeight)
                                .allowsHitTesting(false)
                        }
                    }
            }
            if !searching {
                LCHomePageControl(plan: plan, style: style, darkInk: darkInk, editing: drag.editing,
                                  activity: activity, selection: selection) {
                    if drag.editing { drag.setEditing(false); return }
                    pageBeforeSearch = page
                    page = 0
                    searching = true
                }
                .frame(maxWidth: .infinity)
                .overlay {
                    if !topControls && drag.editing && openFolder == nil { editBar }
                }
                .zIndex(1)
                if showDock { dock(apps, metrics: dockMetrics, pages: plan.count) }
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
    }

    private func pages(_ apps: Content, layout: LCHomeLayout, plan: LCHomePages,
                       margin: CGFloat, width: CGFloat, height: CGFloat) -> some View {
        let count = plan.count
        let columns = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 0), count: layout.columns)
        // Include the badge overhang in the clipped page track. The equal
        // negative inset leaves all resting centers and page breaks intact.
        let top: CGFloat = 14
        let row = layout.rowHeight
        let source = LCHomePageSource { i in
            let items = layout.slice(apps.grid, page: i)
            let commands = plan.commands(on: i)
            let slots = LCHomeSlots(ids: items.map(\.id), columns: layout.columns, rowHeight: row,
                                    side: layout.icon, inset: margin, top: top, page: i,
                                    suffix: commands.map { "command/" + $0.rawValue })
            let tiles = LazyVGrid(columns: columns, alignment: .center, spacing: 0) {
                ForEach(items) { app in
                    tile(app, apps: apps, size: layout.icon, showName: names || searching, pages: count)
                        .frame(height: row, alignment: .top)
                }
                ForEach(commands, id: \.self) { command in
                    commandTile(command, size: layout.icon)
                        .modifier(LCHomeEditingTile(flow: drag.flow, id: "command/" + command.rawValue,
                                                    editing: drag.editing, size: layout.icon))
                        .frame(height: row, alignment: .top)
                }
            }
            .padding(.horizontal, margin)
            .padding(.top, top)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            // Only real apps/folders are drop targets. Dropping on either
            // command appends the dragged tile ahead of this fixed pair.
            .background(LCHomeDropArea(drag: drag, zone: .grid, slots: slots, enabled: !searching))
            Group {
                if height < layout.rowHeight {
                    ScrollView { tiles }
                } else {
                    tiles
                }
            }
        }
        return LCHomeNativePages(selection: selection, activity: activity, drag: drag,
                                 plan: plan, width: width, searching: searching, darkInk: darkInk,
                                 canPan: height >= layout.rowHeight, source: source)
        .padding(.top, -top)
        .onChange(of: count) { newCount in page = min(page, newCount - 1) }
        .onAppear {
            previousCapacity = layout.capacity
            page = min(page, count - 1)
        }
        .onChange(of: layout.capacity) { capacity in
            if !searching && previousCapacity > 0 {
                page = layout.pageKeepingFirstItem(page, previousCapacity: previousCapacity, count: plan.itemCount)
            }
            previousCapacity = capacity
        }
        // Keep keyboard-driven layout changes local to search results.
        .id(searching)
    }

    private var darkInk: Bool {
        theme == .photo && photo.brightness * (1 - dim) > 0.63
    }

    private typealias Content = LCHomeContent<LCAppModel>
    private typealias Item = LCHomeItem<LCAppModel>

    private func change(_ apps: Content, animate: Bool = true, _ edit: (inout LCHomePlacement) -> Void) {
        var next = LCHomePlacement(visible: Set(apps.visible.map(\.id)), saved: board.saved)
        edit(&next)
        let updated = next.saved
        guard updated != board.saved else { return }
        withAnimation(reduceMotion || !animate ? nil : .spring(response: 0.28, dampingFraction: 0.89)) {
            board.save(updated, sorter: sorter)
            if let id = openFolder, !next.folders.contains(where: { $0.id == id }) {
                openFolder = nil
            }
        }
    }

    private func drop(_ source: String, action: LCHomeDrop, apps: Content) {
        guard !searching else { return }
        // Siblings have already sprung into their new slots. Commit their
        // new indices without running a second layout animation in reverse.
        let animate: Bool
        if case .move = action { animate = false } else { animate = true }
        change(apps, animate: animate) { state in
            let names = Set(state.folders.map(\.name))
            let base = LCHomeFolderText.newFolder
            var candidate = base
            var n = 1
            while names.contains(candidate) {
                n += 1
                candidate = "\(base) \(n)"
            }
            state.drop(source, action: action, roots: apps.roots, showDock: showDock, defaultName: candidate)
        }
        if case .takeOut = action { dismissFolder() }
    }

    // A scale about the icon itself would leave the shrunken panel a few
    // dozen points off center near a corner. Solve for the fixed point of
    // the transform including the panel's asymmetric vertical safe area.
    private func folderTransition(in proxy: GeometryProxy) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        let size = proxy.size
        let safe = proxy.safeAreaInsets
        let m = LCHomeFolderMetrics(size: size, safeTop: safe.top, safeBottom: safe.bottom)
        let scale = min(0.38, max(0.14, folderSide / max(1, m.width)))
        let x = anchor.x * (size.width + safe.leading + safe.trailing) - safe.leading
        let y = anchor.y * (size.height + safe.top + safe.bottom) - safe.top
        let pivot = UnitPoint(x: (x - scale * size.width / 2) / max(1, size.width * (1 - scale)),
                              y: (y - scale * (m.top + m.height / 2)) / max(1, size.height * (1 - scale)))
        return .scale(scale: scale, anchor: pivot).combined(with: .opacity)
    }

    private func dismissFolder() {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.245)) { openFolder = nil }
    }

    private func dragSite(id: String, zone: LCHomeZone, apps: Content, pages: Int,
                          turnInside: ((Int) -> Void)? = nil) -> LCHomeDragSite {
        LCHomeDragSite(owner: drag, id: id, zone: zone, leaveFolder: dismissFolder, turnPage: { step in
            if openFolder != nil, let turnInside { turnInside(step); return }
            guard pages > 1, !searching, openFolder == nil else { return }
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.23)) {
                page = max(0, min(pages - 1, page + step))
            }
        }, receive: { source, action in drop(source, action: action, apps: apps) })
    }

    @ViewBuilder private func tile(_ entry: Content.Tile, apps: Content, size: CGFloat,
                                   showName: Bool, pages: Int = 1, zone: LCHomeZone = .grid) -> some View {
        let site = dragSite(id: entry.id, zone: zone, apps: apps, pages: pages)
        switch entry {
        case .app(let item):
            appTile(item, apps: apps, size: size, showName: showName, site: site)
        case .folder(let folder, let members):
            let pinned = apps.pins.contains(folder.id)
            VStack(spacing: 5) {
                LCHomeFolderPreview(folder: folder, members: members, site: site,
                    pinned: pinned, canPin: pinned || apps.pins.count < LCHomeDock.limit, showDock: showDock,
                    open: { editing, point in
                        anchor = point
                        folderSide = size
                        editOnOpen = editing
                        if editing { drag.setEditing(true) }
                        withAnimation(reduceMotion ? nil : .timingCurve(0.20, 0.76, 0.24, 1, duration: 0.34)) { openFolder = folder.id }
                    }, ungroup: { change(apps) { $0.dissolve(folder.id) } },
                    pin: { change(apps) { $0.togglePin(folder.id) } })
                    .frame(width: size, height: size)
                    .overlay { if style == .glass { LCHomeIconRim(side: size) } }
                    .shadow(color: .black.opacity(0.13), radius: 3, y: 1)
                if showName { caption(folder.name) }
            }
            .frame(maxWidth: .infinity)
            .modifier(LCHomeEditingTile(flow: drag.flow, id: folder.id, editing: drag.editing, size: size,
                label: (pinned && showDock ? "lc.home.unpin".loc : LCHomeFolderText.dissolve) + ", " + folder.name,
                minus: {
                    if pinned && showDock { change(apps) { $0.togglePin(folder.id) } }
                    else { ungroup = folder }
                }))
            .transition(reduceMotion ? .identity : .scale(scale: 0.75).combined(with: .opacity))
        }
    }

    private func appTile(_ app: Item, apps: Content, size: CGFloat, showName: Bool,
                         site: LCHomeDragSite) -> some View {
        let pinned = apps.pins.contains(app.id)
        let remove: (() -> Void)?
        if let parent = apps.placement.containing(app.id) {
            remove = {
                change(apps) {
                    $0.drop(app.id, action: .takeOut(parent.id), roots: apps.roots,
                            showDock: showDock, defaultName: "")
                }
            }
        } else { remove = nil }
        let pin = LCHomePin(showDock: showDock, pinned: pinned,
                            enabled: pinned || apps.pins.count < LCHomeDock.limit,
                            site: searching ? nil : site, takeOut: remove) {
            change(apps) { $0.togglePin(app.id) }
        }
        let minus: (() -> Void)?
        let label: String
        if let remove {
            minus = remove
            label = LCHomeFolderText.remove
        } else if pinned && showDock {
            minus = { change(apps) { $0.togglePin(app.id) } }
            label = "lc.home.unpin".loc
        } else {
            if app.model.uiIsShared || app.model.isAppRunning || app.model.isSigningInProgress { minus = nil }
            else { minus = { drag.requestRemoval(app.id) } }
            label = "lc.appBanner.uninstall".loc
        }
        return VStack(spacing: 5) {
            LCAppBanner(appModel: app.model, delegate: delegate, homePin: pin)
                .frame(width: size, height: size)
                .overlay { if style == .glass { LCHomeIconRim(side: size) } }
            if showName { caption(app.model.homeName) }
        }
        .frame(maxWidth: .infinity)
        .modifier(LCHomeEditingTile(flow: drag.flow, id: app.id, editing: drag.editing && !searching,
            size: size, label: label + ", " + app.model.homeName, minus: minus))
    }

    private func folderPanel(_ folder: LCHomeFolder, members: [Item], apps: Content) -> some View {
        let pageCount = max(1, (apps.grid.count + (primary ? 2 : 1) + max(1, previousCapacity) - 1) / max(1, previousCapacity))
        return LCHomeFolderPanel(folder: folder, members: members, drag: drag, style: style,
            startEditing: editOnOpen, close: dismissFolder,
            rename: { name in change(apps) { $0.rename(folder.id, to: name) } },
            tile: { item, size, turn in
                let site = dragSite(id: item.id, zone: .folder(folder.id), apps: apps, pages: pageCount, turnInside: turn)
                return appTile(item, apps: apps, size: size, showName: true, site: site)
            })
    }

    private func caption(_ title: String) -> some View {
        Text(verbatim: title)
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(darkInk && openFolder == nil ? .black : .white)
            .shadow(color: darkInk && openFolder == nil ? .white.opacity(0.42) : .black.opacity(0.82), radius: 2, y: 1)
            .lineLimit(1)
            .minimumScaleFactor(0.82)
            .padding(.horizontal, 2)
            .accessibilityHidden(true)
    }

    private func dock(_ apps: Content, metrics: LCHomeDockMetrics, pages: Int) -> some View {
        let slots = LCHomeShortcut.allCases.filter { primary || $0 != .sources }
        let remaining = max(0, LCHomeDock.limit - apps.dock.count)
        let shape = RoundedRectangle(cornerRadius: metrics.radius, style: .continuous)
        return HStack(spacing: 0) {
            ForEach(apps.dock) { app in
                tile(app, apps: apps, size: metrics.icon, showName: false, pages: pages, zone: .dock)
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
                    LCHomeShortcutIcon(symbol: shortcut.symbol, colors: shortcut.colors, size: metrics.icon, style: style)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(shortcut.title)
                .accessibilityIdentifier("home.\(shortcut.rawValue)")
                .modifier(LCHomeEditingTile(flow: drag.flow, id: "shortcut/" + shortcut.rawValue,
                                            editing: drag.editing, size: metrics.icon))
            }
        }
        .padding(.horizontal, metrics.inset)
        .frame(width: metrics.width, height: metrics.height)
        .background(LCHomeDropArea(drag: drag, zone: .dock,
            slots: LCHomeSlots(ids: apps.dock.map(\.id), columns: apps.dock.count + min(slots.count, remaining),
                               rowHeight: metrics.height, side: metrics.icon, inset: metrics.inset,
                               top: (metrics.height - metrics.icon) / 2,
                               suffix: slots.suffix(remaining).map { "shortcut/" + $0.rawValue }),
            acceptsNew: remaining > 0))
        .background { LCHomeSurface(style: style, role: .dock, shape: shape, darkInk: darkInk) }
    }

    private func commandTile(_ command: LCHomeCommand, size: CGFloat) -> some View {
        let add = command == .add
        let title = add ? "lc.home.add".loc : "lc.home.more".loc
        let colors = add
            ? [Color(red: 0.27, green: 0.91, blue: 0.59), Color(red: 0.02, green: 0.65, blue: 0.38)]
            : [Color(red: 0.47, green: 0.59, blue: 1), Color(red: 0.31, green: 0.23, blue: 0.85)]
        return Menu {
            if add { addOptions } else { options }
        } label: {
            VStack(spacing: 5) {
                LCHomeShortcutIcon(symbol: add ? "plus" : "ellipsis", colors: colors, size: size, style: style)
                if names { caption(title) }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(add && installing)
        .accessibilityLabel(title)
        .accessibilityIdentifier("home.\(command.rawValue)")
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
                .accessibilityIdentifier("home.searchField")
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
                .accessibilityIdentifier("home.cancelSearch")
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: 550)
        .background { LCHomeSurface(style: style, role: .field, shape: Capsule()) }
        .padding(.horizontal, 14)
        .onAppear { focus = true }
    }

    private func closeSearch() {
        guard searching else { return }
        focus = false
        searching = false
        query = ""
        page = pageBeforeSearch
    }
}

struct LCHomeShortcutIcon: View {
    let symbol: String
    let colors: [Color]
    let size: CGFloat
    let style: LCHomeLauncherStyle

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * (symbol == "plus" ? 0.56 : 0.49), weight: symbol == "plus" ? .bold : .semibold))
            .foregroundColor(.white)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            .clipShape(RoundedRectangle(cornerRadius: size * 0.224, style: .continuous))
            .overlay { if style == .glass { LCHomeIconRim(side: size) } }
            .shadow(color: .black.opacity(0.15), radius: 3, y: 1.5)
    }
}

// The page source is created by the parent only when its content changes.
// Keep native paging for search, vertically scrolling layouts and assistive
// navigation. The normal launcher uses a single interruptible layer animation.
private struct LCHomeNativePages: View {
    @ObservedObject var selection: LCHomeSelection
    let activity: LCHomePageActivity
    let drag: LCHomeDrag
    let plan: LCHomePages
    let width: CGFloat
    let searching: Bool
    let darkInk: Bool
    let canPan: Bool
    let source: LCHomePageSource
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.layoutDirection) private var direction
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let count = plan.count
        let page = min(max(selection.page, 0), count - 1)
        if count > 1 && canPan && !searching && !reduceMotion && !voiceOver {
            LCHomePageTrack(source: source, selection: selection, activity: activity, drag: drag,
                            count: count, page: page, rtl: direction == .rightToLeft, active: phase == .active)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            TabView(selection: $selection.page) {
                ForEach(0..<count, id: \.self) { i in source.make(i).tag(i) }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .modifier(LCHomeSwipeObserver(activity: activity, drag: drag, page: page,
                                          count: searching ? 0 : count, width: width))
            .overlay(alignment: .bottom) {
                if searching && count > 1 {
                    LCHomePageDots(plan: plan, current: page, ink: darkInk ? .black : .white)
                        .allowsHitTesting(false)
                }
            }
        }
    }
}
