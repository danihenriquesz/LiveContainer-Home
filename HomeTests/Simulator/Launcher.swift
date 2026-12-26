// Standalone UI test host. It compiles the production launcher, gestures,
// folder layout and controls. No guest executable or extension is installed.
import SwiftUI
import Combine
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
    static var reads = 0
    var sortedApps: [LCAppModel] {
        Self.reads += 1
        return items
    }
    private let items: [LCAppModel] = {
        let args = CommandLine.arguments
        let n = args.contains("-four") ? 75 : args.contains("-one") ? 9 : args.contains("-footer") ? 37 : 42
        return (0..<n).map(LCAppModel.init)
    }()
    let appSortType = AppSortType.defaultOrder
    let customSortOrder: [String] = []
    func getUniqueIdentifier(for app: LCAppModel) -> String? { app.bundleIdentifier }
}

struct SampleContainer { let name = "Default" }

class LCAppModel {
    let index: Int
    var lastLaunched: Date? { index == 2 ? Date(timeIntervalSince1970: 1234) : nil }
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
struct LCAppBannerDelegate { let edit: (LCAppModel) -> Void }
struct LCAppBanner: UIViewRepresentable {
    let appModel: LCAppModel
    let delegate: LCAppBannerDelegate
    let homePin: LCHomePin
    @ObservedObject private var looks = LCHomeLooks.shared

    final class Coordinator {
        var observation: AnyCancellable?
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> LCHomeIcon {
        let icon = LCHomeIcon(frame: .zero)
        if CommandLine.arguments.contains("-windowZoom") && appModel.index == 2 {
            icon.addAction(UIAction { [weak icon] _ in
                guard let icon, let window = icon.window else { return }
                // Mirror the production windowHostingView. Keep this sibling
                // outside the SwiftUI hosting controller's managed views.
                let stage = UIView(frame: window.bounds)
                stage.accessibilityViewIsModal = true
                window.addSubview(stage)
                let host = UIButton(type: .system)
                host.frame = stage.bounds.insetBy(dx: 48, dy: 172)
                host.backgroundColor = .secondarySystemBackground
                host.setTitle("Window", for: .normal)
                host.layer.cornerRadius = 12
                host.accessibilityIdentifier = "home.zoomMissingSource"
                stage.addSubview(host)
                guard LCHomeLaunch.open(host, from: icon) else { return }
                host.accessibilityIdentifier = "home.zoomMissingAnimation"
                guard let group = host.layer.animation(forKey: "home.window.zoom") as? CAAnimationGroup,
                      group.animations?.contains(where: { ($0 as? CABasicAnimation)?.keyPath == "transform" }) == true
                        || UIAccessibility.isReduceMotionEnabled else { return }
                host.accessibilityIdentifier = "home.zoomHost"
                host.addAction(UIAction { [weak host, weak stage] _ in
                    guard let host else { return }
                    _ = LCHomeLaunch.close(host) { stage?.removeFromSuperview() }
                }, for: .touchUpInside)
            }, for: .touchUpInside)
        }
        return icon
    }
    func updateUIView(_ icon: LCHomeIcon, context: Context) {
        icon.actions = {
            UIMenu(children: [
                UIAction(title: "Containers") { _ in },
                UIAction(title: LCHomeLookText.edit) { _ in delegate.edit(appModel) }
            ])
        }
        if CommandLine.arguments.contains("-reflow"), appModel.index == 2,
           context.coordinator.observation == nil, let owner = homePin.site?.owner {
            context.coordinator.observation = owner.flow.$offsets.sink { [weak owner] offsets in
                if owner?.isDragging == true && owner?.flow.lifted != nil &&
                    UserDefaults.standard.string(forKey: "LCHomeOrder.v1") == nil {
                    MotionProbe.displaced = max(MotionProbe.displaced, offsets.count)
                }
            }
        }
        icon.site = homePin.site
        homePin.searchResult?(icon)
        icon.update(model: appModel, dark: false, multitask: false)
        icon.accessibilityIdentifier = "tile\(appModel.index)"
    }
}

// Inspect work on the gesture path without publishing SwiftUI state. Query
// from XCUITest after the page settles, never during a frame.
private struct MotionProbe: UIViewRepresentable {
    static var displaced = 0
    final class Counter: UILabel {
        private var moves = 0
        private var coasts = 0
        private static func hasCoast(_ root: CALayer) -> Bool {
            if let move = root.animation(forKey: "LCHomePageCoast") as? CABasicAnimation,
               move.keyPath == "transform.translation.x", move.duration > 0,
               let a = move.fromValue as? NSNumber, let b = move.toValue as? NSNumber,
               abs(a.doubleValue - b.doubleValue) > 1 { return true }
            for child in root.sublayers ?? [] where hasCoast(child) { return true }
            return false
        }
        @objc func moved(_ note: Notification) {
            guard let sender = note.object as? UIWindow, sender === window else { return }
            moves += 1
            // Check the actual layer synchronously, once per release. On a
            // busy simulator an async callback can outlive a short animation,
            // or callbacks from several earlier pan updates can count it twice.
            guard note.userInfo?["ending"] as? Bool == true else { return }
            if Self.hasCoast(sender.layer) { coasts += 1 }
        }
        override var accessibilityValue: String? {
            get {
                if CommandLine.arguments.contains("-reflow") { return String(MotionProbe.displaced) }
                return "\(LCAppSortManager.reads)/\(moves)/\(coasts)"
            }
            set { }
        }
    }

    func makeUIView(context: Context) -> Counter {
        let view = Counter()
        view.isAccessibilityElement = true
        view.accessibilityIdentifier = "motion.probe"
        view.accessibilityLabel = "Reads and motion requests"
        NotificationCenter.default.addObserver(view, selector: #selector(Counter.moved(_:)),
            name: Notification.Name("LCHomeInteractiveMotion"), object: nil)
        return view
    }

    func updateUIView(_ uiView: Counter, context: Context) {}
}

@main
struct LauncherFixture: App {
    @State private var editing: LCHomeEditTarget?
    @State private var linkResult = "Waiting for an active scene"
    @State private var commandResult = ""

    init() {
        LCObserveFramePacing()
        let defaults = UserDefaults.standard
        if !CommandLine.arguments.contains("-restore") {
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            try? FileManager.default.removeItem(at: support.appendingPathComponent("LCHomeAppearance.v1"))
            defaults.removePersistentDomain(forName: Bundle.main.bundleIdentifier!)
            if CommandLine.arguments.contains("-pair") {
                let pair = [LCHomeWidget(.clock), LCHomeWidget(.calendar)]
                defaults.set(try! JSONEncoder().encode(pair), forKey: "LCHomeWidgets.v1")
            }
            if CommandLine.arguments.contains("-ranked") {
                let now = Date()
                for seconds in [100.0, 60.0, 30.0] {
                    LCHomeLaunchHistory.record("local/sample2", at: now.addingTimeInterval(-seconds))
                }
                LCHomeLaunchHistory.record("local/sample7", at: now)
            }
            let count = CommandLine.arguments.contains("-many") ? 11 : 2
            let folder = LCHomeFolder(id: "folder/test", name: "Notes & Post",
                                      members: (0..<count).map { "local/sample\($0)" })
            let data = try! JSONEncoder().encode([folder])
            defaults.set(String(decoding: data, as: UTF8.self), forKey: "LCHomeFolders.v1")
            if CommandLine.arguments.contains("-import") {
                // Use the production image importer with a real, non-square,
                // wide file, then relaunch to check the persisted thumbnail.
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("icon.png")
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                let bounds = CGRect(x: 0, y: 0, width: 1400, height: 900)
                let input = UIGraphicsImageRenderer(size: bounds.size, format: format).pngData { ctx in
                    UIColor.systemPurple.setFill()
                    ctx.fill(bounds)
                    let star = UIImage(systemName: "star.fill")!.withTintColor(.white, renderingMode: .alwaysOriginal)
                    star.draw(in: CGRect(x: 425, y: 195, width: 550, height: 510))
                }
                try! input.write(to: url)
                let png = try! LCHomeIconImport.png(from: url)
                let thumbnail = UIImage(data: png)!.cgImage!
                precondition(thumbnail.width == 384 && thumbnail.height == 384)
                let untouched = try! Data(contentsOf: url)
                precondition(untouched == input)
                try! Data("corrupt".utf8).write(to: url)
                precondition((try? LCHomeIconImport.png(from: url)) == nil)
                try? FileManager.default.removeItem(at: url)
                try! LCHomeLooks.shared.save(LCAppModel(2).homeKey!, name: nil, icon: .png(png))
            }
            if CommandLine.arguments.contains("-footer") {
                defaults.set("midnight", forKey: "LCHomeTheme")
            }
            if CommandLine.arguments.contains("-light") {
                let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                try! FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
                let size = CGSize(width: 80, height: 160)
                let color = UIGraphicsImageRenderer(size: size).jpegData(withCompressionQuality: 1) { context in
                    UIColor(red: 0.94, green: 0.89, blue: 0.83, alpha: 1).setFill()
                    context.fill(CGRect(origin: .zero, size: size))
                }
                let light = LCHomeWallpaperSample(UIImage(data: color)!)
                precondition((0.85...0.96).contains(light.brightness))
                try! color.write(to: base.appendingPathComponent("LCHomeWallpaper.jpg"))
                defaults.set("photo", forKey: "LCHomeTheme")
                defaults.set(0.0, forKey: "LCHomeDim")
            }
            if CommandLine.arguments.contains("-optics") {
                // A fixed diagonal through the pill and the space between dock
                // icons reveals incorrect crop origins or a flat overlay.
                try! FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
                let size = CGSize(width: 390, height: 844)
                let data = UIGraphicsImageRenderer(size: size).jpegData(withCompressionQuality: 1) { context in
                    let cg = context.cgContext
                    let colors = [UIColor(red: 0.075, green: 0.080, blue: 0.13, alpha: 1).cgColor,
                                  UIColor(red: 0.33, green: 0.34, blue: 0.45, alpha: 1).cgColor,
                                  UIColor(red: 0.81, green: 0.78, blue: 0.73, alpha: 1).cgColor]
                    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                              colors: colors as CFArray, locations: [0, 0.62, 1])!
                    cg.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 680), end: CGPoint(x: 390, y: 820),
                                          options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
                    let path = UIBezierPath()
                    path.move(to: CGPoint(x: 390, y: 450))
                    path.addCurve(to: CGPoint(x: 208, y: 844), controlPoint1: CGPoint(x: 377, y: 570),
                                  controlPoint2: CGPoint(x: 138, y: 640))
                    cg.saveGState()
                    let boundary = UIBezierPath(cgPath: path.cgPath)
                    boundary.addLine(to: CGPoint(x: 390, y: 844))
                    boundary.close()
                    boundary.addClip()
                    cg.drawLinearGradient(gradient, start: CGPoint(x: 120, y: 850), end: CGPoint(x: 377, y: 650),
                                          options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
                    cg.restoreGState()
                    cg.setShadow(offset: .zero, blur: 5, color: UIColor.white.cgColor)
                    UIColor.white.withAlphaComponent(0.78).setStroke()
                    path.lineWidth = 0.8
                    path.stroke()
                }
                let optics = LCHomeWallpaperSample(UIImage(data: data)!)
                precondition(optics.brightness > 0.05 && optics.brightness < 0.63)
                try! data.write(to: support.appendingPathComponent("LCHomeWallpaper.jpg"))
                defaults.set("photo", forKey: "LCHomeTheme")
                defaults.set(0.0, forKey: "LCHomeDim")
            }
            if CommandLine.arguments.contains("-glass") {
                defaults.set("ios26", forKey: "LCHomeLauncherStyle")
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
        let checkingLinks = CommandLine.arguments.contains("-frameCheck")
        guard checkingLinks || CommandLine.arguments.contains("-preview") else { return }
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
                if checkingLinks, let scene = window.windowScene, scene.activationState == .foregroundActive {
                    // Allow UIKit to finish appearance transitions before
                    // testing the hide notification on the first window.
                    let a = UIWindow(windowScene: scene)
                    let b = UIWindow(windowScene: scene)
                    for sample in [a, b] {
                        sample.windowLevel = .init(rawValue: UIWindow.Level.normal.rawValue - 1)
                        sample.rootViewController = UIViewController()
                        sample.isUserInteractionEnabled = false
                        sample.isHidden = false
                    }
                    try? await Task.sleep(nanoseconds: 900_000_000)
                    let curve = LCHomeCoast(distance: 0.7, velocity: 2.1)
                    for hz in [80, 120] {
                        let move = LCHomeTrackController.animation(curve: curve, from: -120, to: -400, peak: hz)
                        var point = [Float](repeating: 0, count: 2)
                        move.timingFunction?.getControlPoint(at: 2, values: &point)
                        guard move.duration == curve.duration, abs(point[0] - curve.x2) < 0.0001, point[1] == 1 else {
                            linkResult = "Wrong release duration or control points"
                            return
                        }
                        let range = move.preferredFrameRateRange
                        guard range.maximum == Float(hz), range.minimum == Float(hz), range.preferred == Float(hz) else {
                            linkResult = "Wrong animation rate"
                            return
                        }
                    }
                    linkResult = LCCheckFrameLinks(a, b)
                    return
                }
                if !checkingLinks, let icon = folder(window) {
                    icon.reveal(editing: true)
                    try? await Task.sleep(nanoseconds: 2_500_000_000)
                    NSLog("Launcher folder preview ready")
                    return
                }
            }
        }
    }

    // Test the production store before SwiftUI gets an opportunity to start
    // its asynchronous task. Use only the disposable host's legacy JPEG.
    @MainActor private func checkPhoto() async -> String {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let url = support.appendingPathComponent("LCHomeWallpaper.jpg")
        guard let data = try? Data(contentsOf: url), let source = UIImage(data: data) else { return "No fixture" }
        let store = LCHomePhotoStore()
        guard let first = store.image, first.size.height <= 384, first.size.height > 0 else { return "No first frame" }
        let light = store.brightness
        let aspect = first.size.width / first.size.height
        guard abs(aspect - source.size.width / source.size.height) < 0.01 else { return "Preview crop" }
        await store.loadIfNeeded()
        guard let full = store.image, full.size == source.size, full.size.height > first.size.height,
              abs(light - store.brightness) < 0.04 else { return "Full image or contrast mismatch" }
        await store.loadIfNeeded()
        guard store.image === full else { return "Decoded again on resume" }
        store.reduceMemory()
        guard store.image === first else { return "Preview discarded" }
        do {
            try FileManager.default.removeItem(at: url)
            await store.loadIfNeeded()
            guard store.image === first else { return "Read failure flashed a preset" }
            try data.write(to: url, options: .atomic)
            await store.loadIfNeeded()
            guard store.image?.size == source.size else { return "Failed to recover" }
            UserDefaults.standard.set("forest", forKey: "LCHomeTheme")
            let preset = LCHomePhotoStore()
            guard preset.image == nil else { return "Preset decoded the photo at startup" }
            await preset.loadIfNeeded()
            preset.reduceMemory()
            guard let small = preset.image, small.size.height <= 384 else { return "No picker preview" }
            UserDefaults.standard.set("photo", forKey: "LCHomeTheme")
            guard store.remove(), store.image == nil, !FileManager.default.fileExists(atPath: url.path)
                else { return "Remove kept the preview" }
            try Data("invalid".utf8).write(to: url)
            let broken = LCHomePhotoStore()
            await broken.loadIfNeeded()
            guard broken.image == nil, broken.remove() else { return "Bad JPEG" }
        } catch { return error.localizedDescription }
        return "OK"
    }

    var body: some Scene {
        WindowGroup {
            if CommandLine.arguments.contains("-photoCheck") {
                Text(linkResult).accessibilityIdentifier("photo.check")
                    .task { linkResult = await checkPhoto() }
            } else {
                home
            }
        }
    }

    private var home: some View {
        TabView {
            NavigationView {
                LCHomeView(delegate: LCAppBannerDelegate { editing = LCHomeEditTarget($0) }, installing: false, progress: 0) { action in
                    guard CommandLine.arguments.contains("-commandCheck") else { return }
                    switch action {
                    case .installFile: commandResult = "installFile"
                    case .list: commandResult = "list"
                    default: commandResult = "unexpected"
                    }
                }
                .navigationBarHidden(true)
                .modifier(LCHomeChrome())
            }.navigationViewStyle(.stack)
        }
        .environmentObject(SharedModel())
        .environmentObject(LCAppSortManager())
        .sheet(item: $editing) { LCHomeAppEditor(target: $0) }
        .overlay {
            if CommandLine.arguments.contains("-frameCheck") {
                Text(linkResult).accessibilityIdentifier("frame.check")
            }
        }
        .overlay(alignment: .topTrailing) {
            if !commandResult.isEmpty {
                Text(commandResult).accessibilityIdentifier("command." + commandResult).allowsHitTesting(false)
            }
            if CommandLine.arguments.contains("-probe") {
                MotionProbe().frame(width: 20, height: 20).allowsHitTesting(false)
            }
        }
        .task { await preview() }
    }
}
