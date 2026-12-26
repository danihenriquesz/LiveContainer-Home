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
    @Published private(set) var widgets: [LCHomeWidget]
    @Published private(set) var hiddenPages: Set<Int>
    private let defaults: UserDefaults

    func setHiddenPages(_ pages: Set<Int>) {
        hiddenPages = pages
        defaults.set(pages.sorted(), forKey: "LCHomeHiddenPages.v1")
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        hiddenPages = Set(defaults.array(forKey: "LCHomeHiddenPages.v1") as? [Int] ?? [])
        widgets = LCHomeWidget.decode(defaults.data(forKey: "LCHomeWidgets.v1"))
        saved = .init(folders: defaults.string(forKey: "LCHomeFolders.v1") ?? "[]",
                      pins: defaults.string(forKey: "LCHomePins") ?? "[]",
                      order: defaults.string(forKey: "LCHomeOrder.v1") ?? "[]")
    }

    func saveWidgets(_ next: [LCHomeWidget]) {
        guard widgets != next, let data = try? JSONEncoder().encode(next) else { return }
        defaults.set(data, forKey: "LCHomeWidgets.v1")
        widgets = next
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
    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) private var darkIcons = false
    @AppStorage("LCHomeLarge") private var large = false
    @StateObject private var board = LCHomeBoard()
    @State private var session: LCHomeFolderSession?
    @State private var receded = false
    @State private var pageOverview = false
    @Environment(\.accessibilityReduceTransparency) private var opaqueLauncher
    @State private var pageOrder = [0]
    private var openFolder: String? { session?.id }
    @State private var ungroup: LCHomeFolder?
    @State private var previousCapacity = 0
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
    @State private var searching = false
    @State private var gallery: LCHomeWidget?
    @State private var widgetPreview: LCHomeWidget?
    @State private var stackingOn: String?
    @State private var removingWidget: LCHomeWidget?
    @State private var gridPageCount = 1
    @State private var widgetLayout: LCHomeLayout?
    @State private var gridItemCount = 0
    private var widgets: [LCHomeWidget] {
        guard let widgetPreview else { return board.widgets }
        if stackingOn != nil { return resolvedWidgets }
        return LCHomeWidget.placing(widgetPreview, in: resolvedWidgets)
    }

    private var resolvedWidgets: [LCHomeWidget] {
        guard let widgetLayout else { return board.widgets }
        return LCHomeWidgetGrid(board.widgets, layout: widgetLayout, itemCount: gridItemCount).resolved(board.widgets)
    }

    private var primary: Bool { shared.multiLCStatus != 2 }

    var body: some View {
        // Only the classic list handles hidden apps and its existing unlock flow.
        let apps = LCHomeContent(sorter.sortedApps, layout: board.saved, query: "", searching: false, showDock: showDock,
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
            }
            .padding(.top, compact ? 4 : (proxy.size.height > 740 ? 24 : 16))
            .padding(.bottom, showDock ? metrics.bottomPadding : (compact ? 4 : 8))
            .frame(width: proxy.size.width, height: proxy.size.height)
            .overlay(alignment: .top) {
                if drag.editing && !searching && openFolder == nil &&
                    proxy.size.height > 740 && proxy.safeAreaInsets.top >= 40 {
                    editBar.offset(y: max(4, proxy.safeAreaInsets.top / 2 - 22) - proxy.safeAreaInsets.top)
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
                }
            }
            .environment(\.homeGlassCanvas, style == .glass ? LCHomeGlassCanvas(wallpaper, in: proxy, fullBleed: true) : nil)
        }
        .statusBar(hidden: (drag.editing && !searching && gallery == nil) || openFolder != nil)
        .background(wallpaper.ignoresSafeArea())
        .scaleEffect(receded && !reduceMotion ? 1.025 : 1)
        .blur(radius: receded && !opaqueLauncher ? 6.5 : 0)
        .animation(reduceMotion ? nil : .easeOut(duration: receded ? 0.20 : 0.175), value: receded)
        .allowsHitTesting(openFolder == nil && !searching && gallery == nil)
        .accessibilityElement(children: .contain)
        .accessibilityHidden(openFolder != nil || searching || gallery != nil)
        .overlay {
            if let session, case let .folder(folder, members)? = apps.groups[session.id] {
                folderPanel(folder, members: members, apps: apps, session: session)
                    .id(ObjectIdentifier(session)).transition(.identity)
            }
        }
        // Keep the entire launcher in the same coordinate system while naming
        // a folder. Search alone follows the on-screen keyboard.
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .overlay {
            if let seed = gallery {
                LCHomeWidgetGallery(seed: seed, modifying: board.widgets.contains { $0.id == seed.id },
                    site: { widgetSite($0, apps: apps, pages: gridPageCount) },
                    close: { showGallery(nil) }, add: { saveWidget($0) })
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom))
            }
            if searching {
                LCHomeSearchPanel(visible: apps.visible, canInstall: primary && !installing,
                                  dismiss: closeSearch, action: { command in
                    closeSearch()
                    perform(command)
                }) { item, size, name, targets in
                    appTile(item, apps: apps, size: size, showName: name, site: nil, targets: targets)
                }
                .transition(.opacity)
            }
        }
        .alert(LCHomeWidgetText.remove, isPresented: Binding(
            get: { removingWidget != nil }, set: { if !$0 { removingWidget = nil } }
        ), presenting: removingWidget) { widget in
            Button(LCHomeWidgetText.remove, role: .destructive) {
                withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.89)) {
                    board.saveWidgets(widget.removingFront(in: resolvedWidgets))
                }
            }
            Button("lc.common.cancel".loc, role: .cancel) {}
        } message: { _ in
            Text(LCHomeWidgetText.removeMessage)
        }
        .onAppear { board.checkSort(sorter); drag.folderTint = folderTint }
        .onChange(of: folderTint) { drag.folderTint = $0 }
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
            if phase == .background { drag.setEditing(false); gallery = nil }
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
        .onChange(of: openFolder) {
            if $0 != nil { activity.reset() } else { receded = false }
        }
        .onChange(of: drag.editing) { if !$0 { pageOverview = false } }
        .onChange(of: showDock) { _ in page = 0 }
        .onChange(of: apps.visible.map(\.id)) { _ in
            if let id = openFolder, apps.groups[id] == nil { session = nil }
            if !apps.visible.isEmpty { board.save(apps.placement.saved, sorter: sorter) }
        }
        .onChange(of: shared.selectedTab) { tab in
            if tab != .apps { drag.setEditing(false); session = nil; gallery = nil; closeSearch() }
        }
    }

    private var editBar: some View {
        HStack {
            Menu {
                addWidgetButton
                Button { drag.setEditing(false); styleOpen = true } label: {
                    Label(LCHomeShortcut.style.title, systemImage: LCHomeShortcut.style.symbol)
                }
                Button { drag.setEditing(false); perform(.organize) } label: {
                    Label("lc.home.arrange".loc, systemImage: "square.grid.2x2")
                }
            } label: { editLabel(LCHomeFolderText.edit) }
            .accessibilityIdentifier("home.edit")
            .opacity(pageOverview ? 0 : 1)
            .offset(y: pageOverview && !reduceMotion ? -48 : 0)
            .disabled(pageOverview)
            Spacer()
            Button {
                if pageOverview { overview(false) } else { drag.setEditing(false) }
            } label: { editLabel(LCHomeFolderText.done) }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home.done")
        }
        .padding(.horizontal, 48)
    }

    private func editLabel(_ label: String) -> some View {
        Text(verbatim: label).font(.system(size: 15, weight: .bold))
            .lineLimit(1).minimumScaleFactor(0.78)
            .foregroundColor(darkInk ? .black : .white)
            .padding(.horizontal, 13).frame(minWidth: 68, minHeight: 28)
            .background { LCHomeSurface(style: style, role: .field, shape: Capsule(), darkInk: darkInk)
                .environment(\.colorScheme, darkInk ? .light : .dark) }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }

    private func launcher(_ apps: Content, size: CGSize, dockMetrics: LCHomeDockMetrics, compact: Bool, topControls: Bool) -> some View {
        let margin = dockMetrics.gridMargin(screenWidth: size.width)
        let gap = showDock ? dockMetrics.gap : (compact ? 3 : 8)
        let footer: CGFloat = 44 + gap + (showDock ? dockMetrics.height + gap : 0)
        let height = max(0, size.height - footer)
        let layout = LCHomeLayout(width: size.width - 2 * margin, height: height,
                                  large: large, names: names)
        let grid = LCHomeWidgetGrid(widgets, layout: layout, itemCount: apps.grid.count)
        let plan = LCHomePages(layout: layout, apps: apps.grid.count, primary: primary, searching: false, grid: grid, hidden: board.hiddenPages)
        return VStack(spacing: gap) {
            pages(apps, layout: layout, plan: plan, grid: grid, margin: margin, width: size.width, height: height)
                .frame(height: height)
                .overlay {
                    if apps.visible.isEmpty && widgets.isEmpty && height > layout.rowHeight + 112 {
                        welcome(compact: compact || height < 400)
                            .padding(.top, layout.rowHeight)
                            .allowsHitTesting(false)
                    }
                }
                .simultaneousGesture(DragGesture(minimumDistance: 16, coordinateSpace: .global)
                    .onEnded { value in
                        guard height >= layout.rowHeight, !drag.editing, !drag.startsInStack(value.startLocation),
                              LCHomePull.opens(value.translation, predicted: value.predictedEndTranslation) else { return }
                        beginSearch()
                    })
            LCHomePageControl(plan: plan, style: style, darkInk: darkInk, editing: drag.editing,
                              activity: activity, selection: selection, interactive: !searching && openFolder == nil,
                              longPress: {
                                  if drag.editing { overview(true) } else { drag.setEditing(true) }
                              }, search: {
                                  if drag.editing { overview(true) } else { beginSearch() }
                              })
                .frame(maxWidth: .infinity)
                .overlay {
                    if !topControls && drag.editing && !searching && openFolder == nil { editBar }
                }
                .zIndex(1)
            if showDock {
                dock(apps, metrics: dockMetrics, pages: plan.count)
                    .offset(y: pageOverview && !reduceMotion ? dockMetrics.height + 70 : 0)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .allowsHitTesting(!pageOverview)
        .accessibilityHidden(pageOverview)
        .opacity(pageOverview ? 0 : 1)
        .scaleEffect(pageOverview && !reduceMotion ? 0.94 : 1)
        .overlay {
            if pageOverview {
                VStack(spacing: 0) {
                    if !topControls { editBar }
                    previews(apps, plan: plan, grid: grid, size: size, margin: margin)
                }
                .transition(reduceMotion ? .opacity : .asymmetric(insertion: .identity,
                    removal: .scale(scale: 1.65).combined(with: .opacity)))
                .accessibilityAction(.escape) { overview(false) }
            }
        }
    }

    private func overview(_ show: Bool) {
        activity.reset()
        withAnimation(reduceMotion ? .easeOut(duration: 0.12) : .timingCurve(0.23, 0.52, 0.24, 1, duration: show ? 0.29 : 0.32)) {
            pageOverview = show
        }
    }

    private func previews(_ apps: Content, plan: LCHomePages, grid: LCHomeWidgetGrid,
                          size: CGSize, margin: CGFloat) -> some View {
        let side = min(126, size.width * 0.237)
        let height = min(1.76 * side, max(side, size.height * 0.275))
        let scale = min(side / max(1, size.width), height / max(1, size.height))
        let gap = min(34, size.width * 0.072)
        let columns = Array(repeating: GridItem(.fixed(side), spacing: gap), count: 3)
        let selected = plan.physical(page)
        let top = min(62, max(8, size.height * 0.087))
        return ScrollViewReader { reader in
            ScrollView(showsIndicators: false) {
                LazyVGrid(columns: columns, spacing: 30) {
                    ForEach(0..<plan.total, id: \.self) { i in
                        let visible = plan.visible.contains(i)
                        VStack(spacing: 5) {
                            Button {
                                if !visible { board.setHiddenPages(board.hiddenPages.subtracting([i])) }
                                page = plan.visible.filter { $0 < i }.count
                                overview(false)
                            } label: {
                                miniature(apps, index: i, plan: plan, grid: grid, size: size, margin: margin)
                                    .scaleEffect(scale, anchor: .top)
                                    .frame(width: side, height: height, alignment: .top)
                                    .background(opaqueLauncher ? Color(white: 0.14) : Color(white: 0.30).opacity(0.43))
                                    .clipShape(RoundedRectangle(cornerRadius: side * 0.145, style: .continuous))
                                    .opacity(visible ? 1 : 0.55)
                                    .contentShape(Rectangle())
                            }
                            .accessibilityLabel(Text("\(i + 1) / \(plan.total)"))
                            .accessibilityIdentifier("home.preview.\(i)")
                            Button {
                                guard !visible || plan.count > 1 else { return }
                                var next = Set(0..<plan.total).subtracting(plan.visible)
                                if visible { next.insert(i) } else { next.remove(i) }
                                let before = plan.physical(page)
                                let kept = (0..<plan.total).filter { !next.contains($0) }
                                page = min(kept.count - 1, kept.filter { $0 < before }.count)
                                board.setHiddenPages(next)
                            } label: {
                                ZStack {
                                    Circle().fill(Color(white: 0.37).opacity(0.44))
                                    if visible {
                                        Image(systemName: "checkmark").font(.system(size: 16, weight: .semibold))
                                            .foregroundColor(.white)
                                    } else {
                                        Circle().strokeBorder(.white.opacity(0.48), lineWidth: 1.5)
                                    }
                                }
                                .frame(width: 36, height: 36)
                                .frame(width: 44, height: 44).contentShape(Rectangle())
                            }
                            .disabled(visible && plan.count == 1)
                            .accessibilityLabel(Text("\(i + 1) / \(plan.total)"))
                            .accessibilityAddTraits(visible ? .isSelected : [])
                            .accessibilityIdentifier("home.visible.\(i)")
                        }
                        .id(i)
                        .modifier(LCHomePageArrival(index: i, current: selected, size: size, side: side, height: height, top: top))
                    }
                }
                .buttonStyle(.plain)
                .padding(.top, top).padding(.bottom, 16)
                .frame(maxWidth: .infinity)
                .onAppear {
                    if CGFloat(selected / 3) * (height + 79) + height + 49 + top > size.height {
                        reader.scrollTo(selected, anchor: .center)
                    }
                }
            }
        }
    }

    private func miniature(_ apps: Content, index: Int, plan: LCHomePages, grid: LCHomeWidgetGrid,
                           size: CGSize, margin: CGFloat) -> some View {
        let layout = grid.layout
        let box = CGRect(origin: .zero, size: size)
        let items = Array(grid.slice(apps.grid, page: index))
        let commands = Array(plan.commands(on: index))
        let slots = LCHomeSlots(ids: items.map(\.id), columns: layout.columns, rowHeight: layout.rowHeight,
                                side: layout.icon, inset: margin, top: 24, freeCells: grid.free(index))
        return ZStack(alignment: .topLeading) {
            ForEach(0..<(items.count + commands.count), id: \.self) { j in
                let rect = slots.frame(j, in: box, rtl: false)
                Group {
                    if j < items.count {
                        backdropTile(items[j], size: layout.icon, showName: names)
                    } else {
                        commandTile(commands[j - items.count], size: layout.icon)
                    }
                }
                .frame(width: rect.width + 16)
                .padding(.leading, max(0, rect.minX - 8)).padding(.top, rect.minY)
            }
            ForEach(widgets) { widget in
                if let spot = grid.spots[widget.id], spot.page == index {
                    let rect = spot.frame(in: box, layout: layout, margin: margin, top: 24, rtl: false)
                    VStack(spacing: 5) {
                        LCHomeWidgetArt(face: widget.face, city: widget.cityIdentifier, site: nil, live: false)
                            .frame(width: rect.width, height: rect.height)
                        if names { caption(widget.face.provider) }
                    }
                    .padding(.leading, rect.minX).padding(.top, rect.minY)
                }
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // Each control owns its actual cell. A stack of offsets leaves all
    // controls with the same layout origin, including VoiceOver hit targets.
    private enum Cell: Identifiable {
        case tile(Content.Tile), command(LCHomeCommand), reserved(Int)
        var id: String {
            switch self {
            case .tile(let entry): return entry.id
            case .command(let command): return "command/" + command.rawValue
            case .reserved(let index): return "empty/" + String(index)
            }
        }
    }

    private func orderedCells(_ items: ArraySlice<Content.Tile>, commands: ArraySlice<LCHomeCommand>,
                              free: [Int]) -> [Cell] {
        let contents = items.map(Cell.tile) + commands.map(Cell.command)
        guard !contents.isEmpty, let last = free.prefix(contents.count).last else { return [] }
        var result = (0...last).map(Cell.reserved)
        for (index, item) in zip(free, contents) { result[index] = item }
        return result
    }

    private func pages(_ apps: Content, layout: LCHomeLayout, plan: LCHomePages, grid: LCHomeWidgetGrid,
                       margin: CGFloat, width: CGFloat, height: CGFloat) -> some View {
        let count = plan.count
        // Include the badge overhang in the clipped page track. The equal
        // negative inset leaves all resting centers and page breaks intact.
        let top: CGFloat = 14
        let row = layout.rowHeight
        let covered = searching || openFolder != nil
        let source = LCHomePageSource { index in
            let i = plan.physical(index)
            let items = grid.slice(apps.grid, page: i)
            let commands = plan.commands(on: i)
            let cells = grid.free(i)
            let box = CGRect(x: 0, y: 0, width: width, height: height + top)
            let slots = LCHomeSlots(ids: items.map(\.id), columns: layout.columns, rowHeight: row,
                                    side: layout.icon, inset: margin, top: top, page: i,
                                    suffix: commands.map { "command/" + $0.rawValue },
                                    freeCells: grid.reserved > 0 ? cells : nil)
            let ordered = orderedCells(items, commands: commands, free: cells)
            let columns = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 0), count: layout.columns)
            let tiles = LazyVGrid(columns: columns, spacing: 0) {
                ForEach(ordered) { cell in
                    switch cell {
                    case .tile(let app):
                        tile(app, apps: apps, size: layout.icon, showName: names, pages: count)
                            .frame(height: row, alignment: .top)
                    case .command(let command):
                        commandTile(command, size: layout.icon)
                            .modifier(LCHomeEditingTile(flow: drag.flow, id: cell.id,
                                                        editing: drag.editing && !receded, size: layout.icon))
                            .frame(height: row, alignment: .top)
                    case .reserved:
                        Color.clear.frame(height: row).allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
            }
            .padding(.horizontal, margin)
            .padding(.top, top)
            .frame(width: width, height: max(height, row) + top, alignment: .top)
            .overlay(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    ForEach(widgets) { widget in
                        if let spot = grid.spots[widget.id], spot.page == i {
                            let frame = spot.frame(in: box, layout: layout, margin: margin, top: top, rtl: false)
                            widgetTile(widget, spot: spot, frame: frame, apps: apps, pages: count, covered: covered)
                                .padding(.leading, frame.minX).padding(.top, frame.minY)
                        }
                    }
                }
                .frame(width: width, height: box.height, alignment: .topLeading)
            }
            .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.84),
                       value: grid.spots)
            // Only real apps/folders are drop targets. Dropping on either
            // command appends the dragged tile ahead of this fixed pair.
            .background(LCHomeDropArea(drag: drag, zone: .grid, slots: slots, acceptsNew: !cells.isEmpty,
                                       enabled: !searching, widgetLayout: layout))
            Group {
                if height < layout.rowHeight {
                    ScrollView { tiles }
                } else {
                    tiles
                }
            }
            // Hide the contents inside each page host while covered.
            .accessibilityHidden(covered || gallery != nil)
            .allowsHitTesting(!covered)
        }
        return Group {
            if covered {
                // Render only the selected page's artwork. The folder still
                // needs its drop geometry for an outward drag, but the live
                // page hosts can expose buttons through a modal overlay.
                source.make(min(max(page, 0), count - 1)).transition(.identity)
            } else {
                LCHomeNativePages(selection: selection, activity: activity, drag: drag,
                                  plan: plan, width: width,
                                  canPan: height >= layout.rowHeight, source: source)
                    .transition(.identity)
            }
        }
        .padding(.top, -top)
        .onChange(of: plan.visible) { pageOrder = $0 }
        .onChange(of: layout) { widgetLayout = $0 }
        .onChange(of: apps.grid.count) { gridItemCount = $0 }
        .onChange(of: count) { newCount in gridPageCount = newCount; page = min(page, newCount - 1) }
        .onAppear {
            gridPageCount = count
            pageOrder = plan.visible
            widgetLayout = layout
            gridItemCount = apps.grid.count
            previousCapacity = layout.capacity
            page = min(page, count - 1)
        }
        .onChange(of: layout.capacity) { capacity in
            if previousCapacity > 0 {
                page = min(count - 1, layout.pageKeepingFirstItem(page, previousCapacity: previousCapacity, count: plan.itemCount))
            }
            previousCapacity = capacity
        }
    }

    private var addWidgetButton: some View {
        Button {
            drag.setEditing(true)
            showGallery(LCHomeWidget(.clock, page: pageOrder[min(max(0, page), pageOrder.count - 1)]))
        } label: { Label(LCHomeWidgetText.add, systemImage: "plus.rectangle.on.rectangle") }
        .accessibilityIdentifier("home.widgetGallery")
    }

    private func showGallery(_ value: LCHomeWidget?) {
        activity.reset()
        withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.9)) { gallery = value }
    }

    private func saveWidget(_ widget: LCHomeWidget, stacking target: String? = nil, detach: Bool = false) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.31, dampingFraction: 0.87)) {
            widgetPreview = nil
            stackingOn = nil
            let current = resolvedWidgets
            var next: [LCHomeWidget]
            if detach {
                next = widget.removingFront(in: current, detach: true)
            } else if let peer = current.first(where: { $0.id == target && $0.accepts(widget) }) {
                next = [widget.placing(on: peer)] + current.filter { $0.id != peer.id && $0.id != widget.id }
            } else {
                next = LCHomeWidget.placing(widget, in: current)
            }
            if let layout = widgetLayout, layout.columns == 4, layout.rows >= 4 {
                next = LCHomeWidgetGrid(next, layout: layout, itemCount: gridItemCount).resolved(next)
            }
            board.saveWidgets(next)
            gallery = nil
        }
    }

    private func widgetSite(_ widget: LCHomeWidget, apps: Content, pages: Int) -> LCHomeDragSite {
        var site = dragSite(id: widget.id, zone: .grid, apps: apps, pages: pages)
        site.widget = widget
        site.widgetPeers = resolvedWidgets
        site.positionWidget = { proposal, target, commit in
            if let proposal, commit { saveWidget(proposal, stacking: target) }
            else {
                if proposal != nil && gallery != nil { showGallery(nil) }
                stackingOn = target
                widgetPreview = proposal
            }
        }
        return site
    }

    private func widgetTile(_ saved: LCHomeWidget, spot: LCHomeWidgetGrid.Spot, frame: CGRect,
                            apps: Content, pages: Int, covered: Bool) -> some View {
        var current = saved
        current.page = spot.page
        current.row = spot.row
        current.column = spot.column
        let widget = current
        let site = covered ? nil : widgetSite(widget, apps: apps, pages: pages)
        let changeSize: (LCHomeWidget.Size) -> Void = { size in
            var resized = widget
            resized.size = size
            saveWidget(resized)
        }
        let menu: () -> UIMenu? = {
            let sizes = LCHomeWidget.Size.allCases.map { size in
                UIAction(title: size.title, image: UIImage(systemName: size.symbol),
                         state: widget.size == size ? .on : .off) { _ in changeSize(size) }
            }
            let edit = UIAction(title: LCHomeWidgetText.edit, image: UIImage(systemName: "square.grid.2x2")) { _ in
                showGallery(widget)
            }
            var children: [UIMenuElement] = []
            if #available(iOS 16, *) {
                let strip = UIMenu(options: .displayInline, children: [edit] + sizes)
                strip.preferredElementSize = .small
                children.append(strip)
            } else {
                children.append(UIMenu(title: LCHomeWidgetText.resize, image: UIImage(systemName: "arrow.up.left.and.arrow.down.right"),
                                       children: sizes))
                children.append(edit)
            }
            if widget.count > 1 {
                children.append(UIAction(title: LCHomeWidgetText.separate, image: UIImage(systemName: "square.on.square")) { _ in
                    saveWidget(widget, detach: true)
                })
            }
            children.append(UIAction(title: LCHomeWidgetText.home, image: UIImage(systemName: "iphone")) { _ in
                drag.setEditing(true)
            })
            children.append(UIAction(title: LCHomeWidgetText.remove, image: UIImage(systemName: "minus.circle"),
                                     attributes: .destructive) { _ in removingWidget = widget })
            return UIMenu(children: children)
        }
        return VStack(spacing: 5) {
            LCHomeWidgetArt(face: widget.face, city: widget.cityIdentifier, site: site, live: !covered && gallery == nil,
                            identifier: "home.widget." + widget.face.rawValue, menu: menu,
                            tap: { showGallery(widget) }, turn: widget.count > 1 ? { step in
                                guard !drag.isDragging else { return }
                                board.saveWidgets(board.widgets.map { $0.id == widget.id ? $0.turning(step) : $0 })
                            } : nil)
                .frame(width: frame.width, height: frame.height)
                .shadow(color: .black.opacity(0.16), radius: 5, y: 3)
                .overlay {
                    if stackingOn == widget.id || widget.count > 1 {
                        RoundedRectangle(cornerRadius: frame.height * LCHomeWidget.corner, style: .continuous)
                            .strokeBorder(.white.opacity(stackingOn == widget.id ? 0.42 : 0.09), lineWidth: 3)
                            .padding(-3)
                            .allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .trailing) {
                    if widget.count > 1 {
                        VStack(spacing: 6) {
                            ForEach(0..<widget.count, id: \.self) { i in
                                Circle().fill(Color.white.opacity(i == widget.index ? 1 : 0.43))
                                    .frame(width: 5, height: 5)
                            }
                        }
                        .shadow(radius: 1.5).padding(.trailing, -11)
                        .accessibilityHidden(true).allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if drag.editing && !covered && widgetPreview == nil && widget.face.isCalendar && widget.count == 1 {
                        LCHomeWidgetGrip(size: widget.size, resize: changeSize)
                    }
                }
            if names { caption(widget.face.provider) }
        }
        .frame(width: frame.width)
        .scaleEffect(stackingOn == widget.id && !reduceMotion ? 1.045 : 1)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: stackingOn == widget.id)
        .modifier(LCHomeEditingTile(flow: drag.flow, id: widget.id, editing: drag.editing && !covered,
                                    size: frame.width, label: LCHomeWidgetText.remove + ", " + widget.face.title,
                                    minus: { removingWidget = widget }))
        .transition(reduceMotion ? .identity : .scale(scale: 0.82).combined(with: .opacity))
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
                session = nil
            }
        }
    }

    private func drop(_ ids: [String], action: LCHomeDrop, apps: Content) -> String? {
        guard !searching, let source = ids.first else { return nil }
        // Siblings have already sprung into their new slots. Commit their
        // new indices without running a second layout animation in reverse.
        let animate: Bool
        if case .takeOut = action { animate = true } else { animate = false }
        change(apps, animate: animate) { state in
            let names = Set(state.folders.map(\.name))
            let base = LCHomeFolderText.folder
            var candidate = base
            var n = 1
            while names.contains(candidate) {
                n += 1
                candidate = "\(base) \(n)"
            }
            state.dropStack(ids, action: action, roots: apps.roots, showDock: showDock,
                            defaultName: candidate, edited: &drag.editedFolders)
        }
        if case .takeOut = action { dismissFolder() }
        if case .group = action { return board.saved.folders.first { $0.members.contains(source) }?.id }
        return nil
    }

    private func dismissFolder() {
        session?.dismiss()
    }

    private func dragSite(id: String, zone: LCHomeZone, apps: Content, pages: Int,
                          turnInside: ((Int) -> Void)? = nil) -> LCHomeDragSite {
        LCHomeDragSite(owner: drag, id: id, zone: zone,
            lastMember: apps.placement.containing(id)?.members.count == 1, leaveFolder: dismissFolder, turnPage: { step in
            if openFolder != nil, let turnInside { turnInside(step); return }
            guard pages > 1, !searching, openFolder == nil else { return }
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.23)) {
                page = max(0, min(pages - 1, page + step))
            }
        }, receive: { ids, action in drop(ids, action: action, apps: apps) })
    }

    private var folderTint: UIColor {
        let base = theme == .photo ? photo.folderColor : UIColor(theme.colors[1])
        return LCHomeFolderIcon.tint(base, dim: dim)
    }

    // Reuse cached artwork, never a screen capture of other open windows.
    // Nothing here can open an app, enter edit mode or respond to VoiceOver.
    private func backdropTile(_ entry: Content.Tile, size: CGFloat, showName: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.224, style: .continuous)
        return VStack(spacing: 5) {
            switch entry {
            case .app(let item):
                Image(uiImage: item.model.homeIcon(darkIcons)).resizable()
                    .frame(width: size, height: size).clipShape(shape)
                if showName { caption(item.model.homeName) }
            case .folder(let folder, let members):
                let box = CGRect(x: 0, y: 0, width: size, height: size)
                ZStack(alignment: .topLeading) {
                    shape.fill(Color(uiColor: folderTint))
                    ForEach(0..<min(9, members.count), id: \.self) { i in
                        let r = LCHomeFolderMotion.thumbnail(i, in: box, rtl: false)
                        Image(uiImage: members[i].model.homeIcon(darkIcons)).resizable()
                            .frame(width: r.width, height: r.height)
                            .clipShape(RoundedRectangle(cornerRadius: r.width * 0.224, style: .continuous))
                            .padding(.leading, r.minX).padding(.top, r.minY)
                    }
                }
                .frame(width: size, height: size)
                if showName { caption(folder.name) }
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    @ViewBuilder private func tile(_ entry: Content.Tile, apps: Content, size: CGFloat,
                                   showName: Bool, pages: Int = 1, zone: LCHomeZone = .grid) -> some View {
        if searching || openFolder != nil {
            backdropTile(entry, size: size, showName: showName)
                .modifier(LCHomeEditingTile(flow: drag.flow, id: entry.id, editing: false, size: size))
                // Leave the original slot clear for the expanding card.
                .opacity(openFolder == entry.id ? 0 : 1)
                .transition(.identity)
        } else {
            interactiveTile(entry, apps: apps, size: size, showName: showName, pages: pages, zone: zone)
        }
    }

    @ViewBuilder private func interactiveTile(_ entry: Content.Tile, apps: Content, size: CGFloat,
                                               showName: Bool, pages: Int, zone: LCHomeZone) -> some View {
        let site = dragSite(id: entry.id, zone: zone, apps: apps, pages: pages)
        switch entry {
        case .app(let item):
            appTile(item, apps: apps, size: size, showName: showName, site: site)
        case .folder(let folder, let members):
            let pinned = apps.pins.contains(folder.id)
            VStack(spacing: 5) {
                LCHomeFolderPreview(folder: folder, members: members, site: site, flow: drag.flow, tint: folderTint,
                    pinned: pinned, canPin: pinned || apps.pins.count < LCHomeDock.limit, showDock: showDock,
                    open: { editing, frame in
                        guard session == nil else { return }
                        drag.pageMoved(ending: true)
                        if editing { drag.setEditing(true) }
                        session = LCHomeFolderSession(id: folder.id, source: frame, rename: editing)
                    }, ungroup: { ungroup = folder },
                    pin: { change(apps) { $0.togglePin(folder.id) } })
                    .frame(width: size, height: size)
                    .overlay {
                        if #available(iOS 26.0, *), style == .glass {
                            LCHomeIconRim(side: size)
                                .modifier(LCHomeLandingRim(flow: drag.flow, id: folder.id))
                        }
                    }
                    .shadow(color: .black.opacity(0.13), radius: 3, y: 1)
                if showName { caption(folder.name) }
            }
            .frame(maxWidth: .infinity)
            .modifier(LCHomeEditingTile(flow: drag.flow, id: folder.id, editing: drag.editing && !receded, size: size))
            .transition(reduceMotion ? .identity : .scale(scale: 0.75).combined(with: .opacity))
        }
    }

    private func appTile(_ app: Item, apps: Content, size: CGFloat, showName: Bool,
                         site: LCHomeDragSite?, targets: LCHomeSearchTargets? = nil) -> some View {
        let pinned = apps.pins.contains(app.id)
        let remove: (() -> Void)?
        if let parent = apps.placement.containing(app.id) {
            remove = {
                change(apps) {
                    $0.dropStack([app.id], action: .takeOut(parent.id), roots: apps.roots,
                                 showDock: showDock, defaultName: "", edited: &drag.editedFolders)
                }
            }
        } else { remove = nil }
        let pin = LCHomePin(showDock: showDock, pinned: pinned,
                            enabled: pinned || apps.pins.count < LCHomeDock.limit,
                            site: site, takeOut: remove,
                            searchResult: targets.map { registry in { registry.register($0, id: app.id) } }) {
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
            if showName {
                if let session, remove != nil {
                    caption(app.model.homeName).modifier(LCHomeFolderDetail(session: session))
                } else {
                    caption(app.model.homeName)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .modifier(LCHomeEditingTile(flow: drag.flow, id: app.id,
            editing: drag.editing && !searching && (!receded || remove != nil),
            size: size, label: label + ", " + app.model.homeName, minus: minus))
    }

    private func folderPanel(_ folder: LCHomeFolder, members: [Item], apps: Content,
                             session: LCHomeFolderSession) -> some View {
        let pageCount = gridPageCount
        return LCHomeFolderPanel(folder: folder, members: members, drag: drag, receded: $receded, style: style,
            session: session, finished: {
                if self.session === session { self.session = nil }
            },
            rename: { name in change(apps) { $0.rename(folder.id, to: name) } },
            tile: { item, size, turn in
                let site = dragSite(id: item.id, zone: .folder(folder.id), apps: apps, pages: pageCount, turnInside: turn)
                return appTile(item, apps: apps, size: size, showName: true, site: site)
            })
    }

    private func caption(_ title: String) -> some View {
        Text(verbatim: title)
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(darkInk && openFolder == nil && !searching ? .black : .white)
            .shadow(color: darkInk && openFolder == nil && !searching ? .white.opacity(0.42) : .black.opacity(0.82), radius: 2, y: 1)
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
                let face = LCHomeShortcutIcon(symbol: shortcut.symbol, colors: shortcut.colors, size: metrics.icon, style: style)
                    .frame(maxWidth: .infinity)
                if searching || openFolder != nil {
                    face.accessibilityHidden(true)
                } else {
                    Button {
                        switch shortcut {
                        case .sources: perform(.tab(.sources))
                        case .style: styleOpen = true
                        case .list: perform(.list)
                        case .settings: perform(.tab(.settings))
                        }
                    } label: { face }
                    .buttonStyle(.plain)
                    .accessibilityLabel(shortcut.title)
                    .accessibilityIdentifier("home.\(shortcut.rawValue)")
                    .modifier(LCHomeEditingTile(flow: drag.flow, id: "shortcut/" + shortcut.rawValue,
                                                editing: drag.editing && !receded, size: metrics.icon))
                }
            }
        }
        .padding(.horizontal, metrics.inset)
        .frame(width: metrics.width, height: metrics.height)
        .background(LCHomeDropArea(drag: drag, zone: .dock,
            slots: LCHomeSlots(ids: apps.dock.map(\.id), columns: apps.dock.count + min(slots.count, remaining),
                               rowHeight: metrics.height, side: metrics.icon, inset: metrics.inset,
                               top: (metrics.height - metrics.icon) / 2,
                               suffix: slots.suffix(remaining).map { "shortcut/" + $0.rawValue }),
            acceptsNew: remaining > 0, enabled: !searching))
        .background { LCHomeSurface(style: style, role: .dock, shape: shape, darkInk: darkInk) }
    }

    @ViewBuilder private func commandTile(_ command: LCHomeCommand, size: CGFloat) -> some View {
        let add = command == .add
        let title = add ? "lc.home.add".loc : "lc.home.more".loc
        let colors = add
            ? [Color(red: 0.27, green: 0.91, blue: 0.59), Color(red: 0.02, green: 0.65, blue: 0.38)]
            : [Color(red: 0.47, green: 0.59, blue: 1), Color(red: 0.31, green: 0.23, blue: 0.85)]
        let face = VStack(spacing: 5) {
            LCHomeShortcutIcon(symbol: add ? "plus" : "ellipsis", colors: colors, size: size, style: style)
            if names { caption(title) }
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        if searching || openFolder != nil || pageOverview {
            face.accessibilityHidden(true)
        } else {
            Menu {
                if add { addOptions } else { options }
            } label: { face }
            .buttonStyle(.plain)
            .disabled(add && installing)
            .accessibilityLabel(title)
            .accessibilityIdentifier("home.\(command.rawValue)")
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
        addWidgetButton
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

    private func beginSearch() {
        guard !searching, openFolder == nil, !drag.isDragging, phase == .active else { return }
        if drag.editing { drag.setEditing(false); return }
        activity.reset()
        drag.pageMoved(ending: true)
        withAnimation(.easeOut(duration: reduceMotion ? 0.12 : 0.22)) { searching = true }
    }

    private func closeSearch() {
        guard searching else { return }
        drag.pageMoved(ending: true)
        withAnimation(.easeOut(duration: reduceMotion ? 0.12 : 0.19)) { searching = false }
    }
}

// Search is a separate keyboard-aware layer. Typing never rebuilds the
// underlying app pages, moves a folder, or writes to Home's page selection.
// Use the system editor for the inactive Return key, cursor scrolling,
// marked text, selection handles and keyboard shortcuts.
private struct LCHomeSearchInput: UIViewRepresentable {
    @Binding var text: String
    @Binding var focus: Bool
    let hasHit: Bool
    let submit: () -> Void

    final class Editor: UITextField, UITextFieldDelegate {
        var owner: LCHomeSearchInput?
        private var pendingFocus = false

        override func didMoveToWindow() {
            super.didMoveToWindow()
            syncFocus()
        }
        func syncFocus() {
            // Present the keyboard after SwiftUI finishes installing the field.
            // A first-run keyboard sheet can otherwise re-enter the layout pass.
            guard window != nil, let owner, owner.focus != isFirstResponder, !pendingFocus else { return }
            pendingFocus = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.pendingFocus = false
                guard self.window != nil, let current = self.owner, current.focus != self.isFirstResponder else { return }
                if current.focus { self.becomeFirstResponder() }
                else { self.resignFirstResponder() }
            }
        }
        @objc func changed() { owner?.text = text ?? "" }
        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            guard let owner, !owner.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
            owner.submit()
            return false
        }
        func textFieldDidBeginEditing(_ textField: UITextField) {
            if owner?.focus == false { owner?.focus = true }
        }
        func textFieldDidEndEditing(_ textField: UITextField) {
            if owner?.focus == true { owner?.focus = false }
        }
    }

    func makeUIView(context: Context) -> Editor {
        let field = Editor()
        field.delegate = field
        field.accessibilityIdentifier = "home.searchField"
        field.attributedPlaceholder = NSAttributedString(string: "lc.home.search".loc,
            attributes: [.foregroundColor: UIColor.white.withAlphaComponent(0.60)])
        field.textColor = .white
        field.font = .systemFont(ofSize: 18)
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.enablesReturnKeyAutomatically = true
        field.keyboardAppearance = .dark
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.addTarget(field, action: #selector(Editor.changed), for: .editingChanged)
        return field
    }

    func updateUIView(_ field: Editor, context: Context) {
        field.owner = self
        if field.markedTextRange == nil && field.text != text { field.text = text }
        let key: UIReturnKeyType = hasHit ? .go : .search
        if field.returnKeyType != key {
            field.returnKeyType = key
            if field.isFirstResponder { field.reloadInputViews() }
        }
        field.syncFocus()
    }

    static func dismantleUIView(_ field: Editor, coordinator: ()) {
        field.owner = nil
        field.delegate = nil
    }
}

private struct LCHomeSearchScroll: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 16.4, *) {
            content.scrollBounceBehavior(.basedOnSize, axes: .vertical)
        } else { content }
    }
}

private struct LCHomeSearchPanel<Tile: View>: View {
    typealias Item = LCHomeItem<LCAppModel>
    typealias Labels = LCHomeWidgetText
    let visible: [Item]
    let canInstall: Bool
    let dismiss: () -> Void
    let action: (LCHomeAction) -> Void
    let tile: (Item, CGFloat, Bool, LCHomeSearchTargets) -> Tile
    @State private var targets = LCHomeSearchTargets()
    @State private var query = ""
    @AppStorage("LCHomeExpandedSuggestions") private var savedExpansion = false
    @State private var showBothRows = false
    private var expansionAnimation: Animation? {
        guard !reduceMotion else { return nil }
        return showBothRows ? .timingCurve(0.23, 0.32, 0.15, 1, duration: 0.411)
                            : .timingCurve(0.26, 0.55, 0.16, 1, duration: 0.448)
    }
    @State private var expanded = false
    @State private var appeared = false
    @State private var focus = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var opaque

    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var browse: Bool { term.isEmpty }

    private func ranked() -> [Item] {
        let q = term
        if q.isEmpty {
            return LCHomeLaunchHistory.suggestions(visible)
        }
        let matches = visible.filter { $0.model.matchesHomeSearch(q) }
        return matches.sorted {
            LCHomeSearchRank.score($0.model.homeName, query: q) < LCHomeSearchRank.score($1.model.homeName, query: q)
        }
    }

    var body: some View {
        let results = ranked()
        let hit = browse ? nil : results.first
        let hits = browse ? 8 : LCHomeSearchRank.topCount(results.prefix(4).map { $0.model.homeName }, query: term)
        return GeometryReader { proxy in
            let width = min(570, max(1, proxy.size.width - 36))
            let size = min(64, max(34, (width - 8) * 0.168))
            VStack(spacing: 6) {
                GeometryReader { available in
                    ScrollView {
                    VStack(alignment: .leading, spacing: 3) {
                        if !results.isEmpty {
                            title(browse ? LCHomeFolderText.suggestions : Labels.top, more: browse && results.count > 4)
                            suggestionGrid(Array(results.prefix(hits)), size: size)
                            .padding(.bottom, 7)
                        } else if browse {
                            Text("lc.home.none".loc).font(.headline).padding(.top, 40)
                        } else {
                            externalSearch
                        }
                        if browse {
                            if canInstall {
                                quick(Labels.install, icon: "arrow.down.doc.fill", color: .indigo,
                                      id: "install", command: .installFile)
                                Divider().padding(.leading, 37)
                            }
                            quick("lc.home.library".loc, icon: "list.bullet", color: .blue, id: "library", command: .list)
                        } else if let hit {
                            title(Labels.suggestions, more: false).padding(.top, 12)
                            Divider()
                            Button { query = hit.model.homeName; focus = true } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "magnifyingglass").frame(width: 26, height: 26)
                                        .background(Color.white.opacity(0.17), in: Circle())
                                    Text(verbatim: hit.model.homeName).fontWeight(.medium).lineLimit(1)
                                    Spacer()
                                    Image(systemName: "arrow.up.left")
                                }
                                .frame(minHeight: 44).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .padding(.vertical, 5)
                            .accessibilityIdentifier("home.completeSearch")
                            if results.count > hits {
                                title(Labels.apps, more: results.count > hits + 3).padding(.top, 12)
                                ForEach(results.dropFirst(hits).prefix(expanded ? results.count : 3)) { item in
                                    Divider()
                                    HStack(spacing: 14) {
                                        tile(item, min(size, 57), false, targets).frame(width: size)
                                        Text(verbatim: item.model.homeName).font(.body.weight(.medium)).lineLimit(1)
                                            .accessibilityHidden(true)
                                        Spacer()
                                    }
                                    .frame(minHeight: 76)
                                    .contentShape(Rectangle())
                                    .onTapGesture { targets.open(item.id) }
                                }
                            }
                        }
                    }
                    .frame(width: width)
                    .animation(expansionAnimation, value: showBothRows)
                    .padding(.top, 9)
                    .frame(maxWidth: .infinity, minHeight: available.size.height, alignment: .top)
                    // The scroll view itself consumes touches. Its full-height
                    // content needs a tappable background beneath the controls.
                    .background(Color.clear.contentShape(Rectangle()).onTapGesture(perform: cancel))
                    .offset(y: appeared || reduceMotion ? 0 : -14)
                    .opacity(appeared ? 1 : 0)
                    .animation(.easeOut(duration: 0.20).delay(reduceMotion ? 0 : 0.055), value: appeared)
                    }
                    .modifier(LCHomeSearchScroll())
                    .clipped()
                    .id(term)
                }
                searchField(hit: hit)
                    .frame(width: min(590, max(1, proxy.size.width - 14)))
                    .scaleEffect(x: appeared || reduceMotion ? 1 : 0.32, y: appeared || reduceMotion ? 1 : 0.72)
                    .offset(y: appeared || reduceMotion ? 0 : -48)
                    .animation(.timingCurve(0.18, 0.58, 0.32, 1, duration: 0.26), value: appeared)
            }
            .padding(.bottom, 5)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .background {
            ZStack {
                if opaque { Color(white: 0.17) }
                else {
                    Rectangle().fill(.ultraThinMaterial)
                    Color.black.opacity(0.47)
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
        .foregroundColor(.white)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, cancel)
        .onChange(of: term) { _ in expanded = false }
        .onAppear { showBothRows = savedExpansion; appeared = true; focus = true }
    }

    // Keep both rows at their final coordinates. Animate one clipping
    // boundary so a quick reversal can start at the presentation height.
    private func suggestionGrid(_ items: [Item], size: CGFloat) -> some View {
        let open = browse && items.count > 4 && showBothRows
        let height = size + 53
        let pitch = size + 34
        let fade = Animation.easeInOut(duration: open ? 0.265 : 0.205).delay(open ? 0.055 : 0)
        return VStack(spacing: 0) {
            suggestionRow(Array(items.prefix(4)), size: size)
            if items.count > 4 {
                suggestionRow(Array(items.dropFirst(4).prefix(4)), size: size)
                    .opacity(open ? 1 : 0)
                    .animation(reduceMotion ? nil : fade, value: open)
                    .allowsHitTesting(open)
                    .accessibilityHidden(!open)
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 19)
        .fixedSize(horizontal: false, vertical: true)
        .frame(height: height + (open ? pitch : 0), alignment: .top)
        .background(plate)
        .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
    }

    private func suggestionRow(_ items: [Item], size: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(items) { item in
                tile(item, size, true, targets)
                    .frame(maxWidth: .infinity)
            }
            ForEach(items.count..<4, id: \.self) { _ in
                Color.clear.frame(maxWidth: .infinity).allowsHitTesting(false)
            }
        }
        .frame(height: size + 34, alignment: .top)
    }

    private var plate: some View {
        RoundedRectangle(cornerRadius: 19, style: .continuous)
            .fill(opaque ? Color(white: 0.28) : Color.white.opacity(0.12))
    }

    private func title(_ text: String, more: Bool) -> some View {
        HStack {
            Text(verbatim: text)
            Spacer()
            if more {
                Button((browse ? showBothRows : expanded) ? LCHomeFolderText.less : LCHomeFolderText.more) {
                    if browse {
                        showBothRows.toggle()
                        savedExpansion = showBothRows
                    } else {
                        withAnimation(expansionAnimation) { expanded.toggle() }
                    }
                }
                .accessibilityIdentifier(browse ? "home.expandSuggestions" : "home.expandSearch")
            }
        }
        .font(.system(size: 14, weight: .medium))
        .foregroundColor(.white.opacity(0.71))
        .frame(minHeight: 23)
    }

    private func quick(_ title: String, icon: String, color: Color, id: String, command: LCHomeAction) -> some View {
        Button { focus = false; action(command) } label: {
            HStack(spacing: 13) {
                Image(systemName: icon).font(.system(size: 14, weight: .semibold)).frame(width: 25, height: 25)
                    .background(color, in: RoundedRectangle(cornerRadius: 6))
                Text(verbatim: title).font(.system(size: 16, weight: .semibold))
                Spacer()
                Image(systemName: id == "install" ? "square.and.arrow.down" : "arrow.up.forward.circle")
                    .font(.system(size: 16)).foregroundColor(.white.opacity(0.66))
            }
            .frame(minHeight: 50).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.quick." + id)
    }

    // Build URLs only after an explicit tap. Typing, completing and
    // pressing Return with no local match never send the query off-device.
    private var externalSearch: some View {
        Group {
            title(Labels.suggestions, more: false)
            Divider()
            destination(term, symbol: "safari.fill", id: "web", service: "https://duckduckgo.com/", key: "q")
            title(Labels.inApps, more: false).padding(.top, 7)
            Divider()
            destination(Labels.store, symbol: "a.square.fill", id: "store", service: "https://apps.apple.com/search", key: "term")
            Divider().padding(.leading, 37)
            destination(Labels.maps, symbol: "map.fill", id: "maps", service: "https://maps.apple.com/", key: "q")
        }
    }

    private func destination(_ label: String, symbol: String, id: String, service: String, key: String) -> some View {
        Button {
            var url = URLComponents(string: service)
            url?.queryItems = [URLQueryItem(name: key, value: term)]
            if let link = url?.url { UIApplication.shared.open(link, options: [:], completionHandler: nil) }
        } label: {
            HStack(spacing: 13) {
                Image(systemName: symbol).font(.system(size: 18, weight: .medium))
                    .foregroundColor(.blue).frame(width: 24, height: 24)
                    .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 6))
                Text(verbatim: label).font(.system(size: 16, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
                if id == "web" {
                    Text(verbatim: "DuckDuckGo").font(.caption2).foregroundColor(.white.opacity(0.75)).fixedSize()
                    Image(systemName: "arrow.up.right").foregroundColor(.white.opacity(0.65))
                }
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(id == "web" ? "DuckDuckGo, " + label : label)
        .accessibilityIdentifier("home.destination." + id)
    }

    private func cancel() {
        focus = false
        dismiss()
    }

    private func searchField(hit: Item?) -> some View {
        HStack(spacing: 0) {
            Button(action: cancel) {
                Image(systemName: "magnifyingglass").font(.body.weight(.medium))
                    .frame(width: 40, height: 44).contentShape(Rectangle())
            }
            .accessibilityIdentifier("home.cancelSearch")
            .accessibilityLabel("lc.common.cancel".loc)
            LCHomeSearchInput(text: $query, focus: $focus, hasHit: hit != nil) {
                if let hit { targets.open(hit.id) } else { focus = false }
            }
                .frame(maxWidth: .infinity, maxHeight: 44)
                .font(.system(size: 18))
                .overlay(alignment: .leading) {
                    if let hit, query.count < 17 {
                        HStack(spacing: 3) {
                            Text(verbatim: query).hidden().fixedSize()
                            let label = hit.model.homeName
                            Text(verbatim: " — " + (label.localizedCaseInsensitiveCompare(term) == .orderedSame ? Labels.open : label) + " ")
                                .lineLimit(1).foregroundColor(.white.opacity(0.78))
                                .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 5))
                            Spacer(minLength: 0)
                        }
                        .clipped().allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
            if !query.isEmpty {
                Button { query = ""; focus = true } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(.white.opacity(0.78))
                        .frame(width: 40, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("lc.home.clear".loc)
                .accessibilityIdentifier("home.clearSearch")
            }
        }
        .padding(.trailing, 4)
        .frame(height: 44)
        .background(opaque ? Color(white: 0.36) : Color.white.opacity(0.285),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .buttonStyle(.plain)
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
// Keep native paging for vertically scrolling layouts and assistive
// navigation. The normal launcher uses a single interruptible layer animation.
private struct LCHomeNativePages: View {
    @ObservedObject var selection: LCHomeSelection
    let activity: LCHomePageActivity
    let drag: LCHomeDrag
    let plan: LCHomePages
    let width: CGFloat
    let canPan: Bool
    let source: LCHomePageSource
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.layoutDirection) private var direction
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let count = plan.count
        let page = min(max(selection.page, 0), count - 1)
        if count == 1 {
            source.make(0).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        } else if canPan && !reduceMotion && !voiceOver {
            LCHomePageTrack(source: source, selection: selection, activity: activity, drag: drag,
                            count: count, page: page, rtl: direction == .rightToLeft, active: phase == .active)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            TabView(selection: $selection.page) {
                ForEach(0..<count, id: \.self) { i in source.make(i).tag(i) }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .modifier(LCHomeSwipeObserver(activity: activity, drag: drag, page: page,
                                          count: count, width: width))
        }
    }
}

// The page host is replaced by a ScrollView. Animate the cards themselves
// on appearance, including when SwiftUI reuses the parent overlay.
private struct LCHomePageArrival: ViewModifier {
    let index: Int
    let current: Int
    let size: CGSize
    let side: CGFloat
    let height: CGFloat
    let top: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arrived = false

    func body(content: Content) -> some View {
        let x = CGFloat(index % 3 - 1) * (side + min(34, size.width * 0.072))
        let y = top + CGFloat(index / 3) * (height + 79) + height / 2
        let travel = CGFloat(index - current) * size.width - x
        let zoom = min(4.22, size.width / max(1, side))
        let delay = 0.069 * Double(min(6, abs(index - current)))
        let settled = arrived || reduceMotion
        return content
            .scaleEffect(settled ? 1 : zoom)
            .offset(x: settled ? 0 : travel, y: settled ? 0 : size.height / 2 - y + 24 * (zoom - 1))
            .opacity(settled || index == current ? 1 : 0)
            .onAppear {
                withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.86).delay(delay)) {
                    arrived = true
                }
            }
    }
}
