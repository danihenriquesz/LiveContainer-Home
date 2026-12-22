// Standalone UI test host. It compiles the production launcher, gestures,
// folder layout and controls. No guest executable or extension is installed.
import SwiftUI
import UIKit

extension String {
    var loc: String {
        switch self {
        case "lc.home.add": return "Add app"
        case "lc.home.more": return "More options"
        case "lc.home.file": return "Choose an IPA file"
        case "lc.home.library": return "Full app list"
        default: return split(separator: ".").last.map { $0.capitalized } ?? self
        }
    }
}

extension UserDefaults {
    static func sideStoreExist() -> Bool { false }
}

enum LCUtils { static let appGroupUserDefault = UserDefaults.standard }
enum LCTabIdentifier { case sources, apps, settings, tweaks }
class SharedModel: ObservableObject {
    var multiLCStatus = 0
    @Published var selectedTab = LCTabIdentifier.apps
}
enum AppSortType: String { case defaultOrder, custom }
final class LCAppSortManager: ObservableObject {
    let sortedApps = (0..<(CommandLine.arguments.contains("-footer") ? 37 : 42)).map(LCAppModel.init)
    let appSortType = AppSortType.defaultOrder
    let customSortOrder: [String] = []
    func getUniqueIdentifier(for app: LCAppModel) -> String? { app.bundleIdentifier }
}

struct SampleContainer { let name = "Default" }

class LCAppModel {
    let index: Int
    var appInfo: LCAppModel { self }
    let uiIsHidden = false, isHidden = false, uiIsShared = false, isAppRunning = false, isSigningInProgress = false, uiIsLocked = false
    let signProgress = 0
    let uiContainers = [SampleContainer()]
    var uiSelectedContainer: SampleContainer? { uiContainers.first }
    var relativeBundlePath: String? { bundleIdentifier }
    var bundleIdentifier: String { "sample\(index)" }
    let displayName: String
    init(_ i: Int) {
        index = i
        let names = ["Notes", "Post", "Garden", "Books", "Sound", "Camera", "Journal", "Trails",
                     "Markets", "Focus", "Finance", "Museum", "Studio", "Travel", "Lake", "Weather"]
        let last = ["Mail", "Plants", "Reading", "Podcasts", "Photos", "Calendar",
                    "Hiking", "Investing", "Sleep", "Cards", "Gallery", "Draw"]
        if (25...36).contains(i) { displayName = last[i - 25] }
        else { displayName = i < names.count ? names[i] : "Icon \(i)" }
    }
    private lazy var icon: UIImage = {
        let symbols = ["pencil", "envelope.fill", "leaf.fill", "book.fill", "waveform", "camera.fill",
                       "calendar", "mountain.2.fill", "chart.bar.fill", "moon.fill", "wallet.pass.fill", "building.columns.fill"]
        let colors: [UIColor] = [.systemOrange, .systemBlue, .systemGreen, .systemTeal, .systemPink, .darkGray, .systemPurple]
        return UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { _ in
            colors[index % colors.count].setFill()
            UIRectFill(CGRect(x: 0, y: 0, width: 64, height: 64))
            let icon = UIImage(systemName: symbols[index % symbols.count])!.withTintColor(.white, renderingMode: .alwaysOriginal)
            let scale = 37 / max(icon.size.width, icon.size.height)
            let w = scale * icon.size.width, h = scale * icon.size.height
            icon.draw(in: CGRect(x: 32 - w / 2, y: 32 - h / 2, width: w, height: h))
        }
    }()
    func iconIsDarkIcon(_ dark: Bool) -> UIImage? { icon }
}
struct LCAppBannerDelegate {}
struct LCAppBanner: UIViewRepresentable {
    let appModel: LCAppModel
    let delegate: LCAppBannerDelegate
    let homePin: LCHomePin

    func makeUIView(context: Context) -> LCHomeIcon {
        let icon = LCHomeIcon(frame: .zero)
        icon.actions = { UIMenu(children: [UIAction(title: "Containers") { _ in }]) }
        return icon
    }
    func updateUIView(_ icon: LCHomeIcon, context: Context) {
        icon.site = homePin.site
        icon.update(model: appModel, dark: false, multitask: false)
        icon.accessibilityIdentifier = "tile\(appModel.index)"
    }
}

@main
struct LauncherFixture: App {
    init() {
        let defaults = UserDefaults.standard
        if !CommandLine.arguments.contains("-restore") {
            defaults.removePersistentDomain(forName: Bundle.main.bundleIdentifier!)
            let count = CommandLine.arguments.contains("-many") ? 11 : 2
            let folder = LCHomeFolder(id: "folder/test", name: "Notes & Post",
                                      members: (0..<count).map { "local/sample\($0)" })
            let data = try! JSONEncoder().encode([folder])
            defaults.set(String(decoding: data, as: UTF8.self), forKey: "LCHomeFolders.v1")
            if CommandLine.arguments.contains("-footer") {
                defaults.set("midnight", forKey: "LCHomeTheme")
            }
            if CommandLine.arguments.contains("-pinned") {
                defaults.set(LCHomeDock.encode([folder.id, "local/sample2"]), forKey: "LCHomePins")
            }
        }
    }
    // Cold simulator launches can stall the accessibility daemon. Open a
    // real folder once before starting XCUITest, so simctl can also capture
    // the layout independently of the test runner.
    @MainActor private func preview() async {
        guard CommandLine.arguments.contains("-preview") else { return }
        func folder(_ root: UIView) -> LCHomeFolderIcon? {
            if let icon = root as? LCHomeFolderIcon, !icon.bounds.isEmpty { return icon }
            for child in root.subviews {
                if let icon = folder(child) { return icon }
            }
            return nil
        }
        for _ in 0..<90 {
            try? await Task.sleep(nanoseconds: 300_000_000)
            let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }
            for window in windows where window.isKeyWindow {
                if let icon = folder(window) {
                    icon.reveal(editing: true)
                    try? await Task.sleep(nanoseconds: 2_500_000_000)
                    let ready = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Documents/preview.ready")
                    try? Data().write(to: ready)
                    return
                }
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            TabView {
                NavigationView {
                    LCHomeView(delegate: LCAppBannerDelegate(), installing: false, progress: 0) { _ in }
                        .navigationBarHidden(true)
                        .modifier(LCHomeChrome())
                }.navigationViewStyle(.stack)
            }
            .environmentObject(SharedModel())
            .environmentObject(LCAppSortManager())
            .task { await preview() }
        }
    }
}
