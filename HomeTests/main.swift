// Build with LCHomeLayout.swift. No simulator or test account required.
import Foundation
#if os(macOS)
// The command-line test runner does not link UIKit's CoreGraphics overlay.
import CoreGraphics
// Preserve completed suites in the CI log even if the next check traps.
setlinebuf(stdout)
#endif

let widths: [CGFloat] = [0, 248, 296, 351, 366, 406, 480, 624, 720, 988, 1310]
do {
    func pull(_ x: CGFloat, _ y: CGFloat, _ projected: CGFloat) -> Bool {
        LCHomePull.opens(CGSize(width: x, height: y), predicted: CGSize(width: x, height: projected))
    }
    precondition(pull(6, 48, 48) && pull(-1, 25, 150))
    precondition(!pull(60, 50, 140) && !pull(0, 62, 18))
    precondition(!pull(0, -50, -148) && !pull(0, 19, 100))
    precondition(!pull(.nan, 60, 150) && !pull(0, 50, .infinity))
    for pages in 1...8 {
        precondition(LCHomeFolderMotion.pageCount(occupied: pages, editing: true) == pages + 1)
        precondition(LCHomeFolderMotion.pageCount(occupied: pages, editing: false) == pages)
    }
    for w in widths where w > 0 {
        for scale: CGFloat in [0.35, 0.75, 1] {
            let host = CGRect(x: 12, y: 30, width: w * scale, height: 610 * scale)
            for point in [CGPoint(x: 12, y: 49), CGPoint(x: w - 76, y: 612)] {
                let icon = CGRect(origin: point, size: CGSize(width: 62, height: 62))
                let t = LCHomeLaunchMotion.origin(icon: icon, target: host)
                precondition(abs(host.midX + t.x - icon.midX) < 0.001)
                precondition(abs(host.midY + t.y - icon.midY) < 0.001)
                precondition(abs(host.width * t.sx - icon.width) < 0.001)
                precondition(abs(host.height * t.sy - icon.height) < 0.001)
            }
        }
    }
    print("OK: 60 launch rectangles, folder edit pages and vertical search intent")
}
let heights: [CGFloat] = [0, 50, 104, 215, 308, 424, 535, 617, 744, 960, 1280]
var combinations = 0

for width in widths {
    for height in heights {
        for names in [false, true] {
            for large in [false, true] {
                let layout = LCHomeLayout(width: width, height: height, large: large, names: names)
                precondition(layout.rows > 0 && layout.columns > 0)
                precondition(layout.icon >= 44)
                if width >= 296 && width < 500 {
                    precondition(layout.columns == (large ? 3 : 4))
                }
                if width >= 44 { precondition(CGFloat(layout.columns) * layout.icon <= width) }
                if layout.rows > 1 { precondition(CGFloat(layout.rows) * layout.rowHeight <= height) }
                for n in [0, 1, layout.capacity - 1, layout.capacity, layout.capacity + 1, 100, 377] {
                    let apps = Array(0..<n)
                    let count = layout.pages(for: n)
                    let pages = (0..<count).map { layout.slice(apps, page: $0) }
                    precondition(count >= 1 && pages.flatMap { $0 } == apps)
                    precondition(pages.allSatisfy { $0.count <= layout.capacity })
                    precondition(n == 0 || !pages.last!.isEmpty)
                    precondition(layout.slice(apps, page: -1).isEmpty)
                    precondition(layout.slice(apps, page: count).isEmpty)
                    combinations += 1
                }
            }
        }
    }
}

// Pinning, adding a folder and sorting can change the number of grid items.
// The command tiles always follow that list and are not included in it.
private func checkCommands(_ layout: LCHomeLayout, _ apps: Int, primary: Bool, searching: Bool) {
    let plan = LCHomePages(layout: layout, apps: apps, primary: primary, searching: searching)
    let expected: [LCHomeCommand] = searching ? [] : (primary ? [.add, .more] : [.more])
    precondition(plan.itemCount == apps + expected.count)
    precondition(plan.count == layout.pages(for: plan.itemCount))
    let ids = Array(0..<apps)
    var commands: [LCHomeCommand] = []
    for index in 0..<plan.count {
        let tiles = layout.slice(ids, page: index)
        if !commands.isEmpty { precondition(tiles.isEmpty) }
        let buttons = plan.commands(on: index)
        precondition(tiles.count + buttons.count <= layout.capacity)
        if layout.capacity >= 2 && index < plan.count - 1 { precondition(buttons.isEmpty) }
        if plan.itemCount > 0 { precondition(!tiles.isEmpty || !buttons.isEmpty) }
        commands.append(contentsOf: buttons)
        let dots = plan.dots(around: index)
        precondition(dots.count == min(7, plan.count) && dots.contains(index))
        precondition(dots.lowerBound >= 0 && dots.upperBound <= plan.count)
    }
    precondition(commands == expected)
    precondition(plan.commands(on: -1).isEmpty && plan.commands(on: plan.count).isEmpty)
}

var commandChecks = 0
for width in widths {
    for height in heights {
        for large in [false, true] {
            let layout = LCHomeLayout(width: width, height: height, large: large, names: true)
            let capacity = layout.capacity
            for n in [0, 1, max(0, capacity - 2), capacity - 1, capacity, capacity + 1, 2 * capacity - 1, 377] {
                for primary in [false, true] {
                    for searching in [false, true] {
                        checkCommands(layout, n, primary: primary, searching: searching)
                        commandChecks += 1
                    }
                }
            }
        }
    }
}

for w: CGFloat in [248, 320, 375, 390, 402, 414, 428, 430, 440, 768, 1024] {
    for bottom: CGFloat in [0, 20, 21, 34, 40, 49, 83] {
        for compact in [false, true] {
            let dock = LCHomeDockMetrics(width: w, safeBottom: bottom, compact: compact)
            precondition(dock.width <= w && dock.icon >= 44)
            precondition(4 * dock.icon + 2 * dock.inset <= dock.width)
            precondition(dock.height > dock.icon && dock.radius < dock.height / 2)
            if bottom == 34 { precondition(bottom + dock.bottomPadding == 24) }
            if bottom == 0 || bottom > 40 { precondition(dock.bottomPadding > 0) }
            if !compact && w >= 375 && w <= 440 {
                precondition(2 * dock.gridMargin(screenWidth: w) + dock.width - 2 * dock.inset == w)
            }
        }
    }
}
print("OK: \(commandChecks) command placements, dot windows, Dock alignment and indicator clearance")

// Simulate resuming a drag near the threshold, returning from overscroll,
// reversing mid-gesture and a sweep across multiple dots in one touch event.
for rtl in [true, false] {
    for count in [1, 2, 4, 7, 11, 40] {
        let sign: CGFloat = rtl ? -1 : 1
        for start in 0..<count {
            var scrub = LCHomeScrub(start: start, count: count, rtl: rtl)
            scrub.update(x: 3, y: 1)
            precondition(!scrub.moved && scrub.page == start)
            scrub.update(x: sign * 900, y: 1)
            precondition(scrub.moved && scrub.page == count - 1)
            scrub.update(x: sign * 888, y: 1)
            precondition(scrub.page == max(0, count - 2))
            scrub.update(x: -sign * 900, y: 1)
            precondition(scrub.page == 0)
            scrub.update(x: -sign * 888, y: 1)
            precondition(scrub.page == min(1, count - 1))
            precondition(LCHomeScrub.preview(start: start, count: count, fraction: sign * -0.51, rtl: rtl) == min(count - 1, start + 1))
            precondition(LCHomeScrub.preview(start: start, count: count, fraction: sign * 0.48, rtl: rtl) == start)
        }
    }
}
let tap = LCHomeScrub(start: 0, count: 4, rtl: false)
precondition(tap.isSearchTap(inside: true, duration: 0.08))
precondition(tap.isSearchTap(inside: true, duration: 0.27))
precondition(!tap.isSearchTap(inside: false, duration: 0.08))
precondition(!tap.isSearchTap(inside: true, duration: 0.55))
var vertical = LCHomeScrub(start: 0, count: 4, rtl: false)
vertical.update(x: 4, y: 15)
vertical.update(x: 63, y: 14)
precondition(vertical.rejected && !vertical.moved && vertical.page == 0)
var jitter = LCHomeScrub(start: 0, count: 4, rtl: false)
for x: CGFloat in [11, 10, 9, 8, 11, 9] {
    jitter.update(x: x, y: 0)
    precondition(jitter.page == 1)
}
jitter.update(x: 0, y: 0)
precondition(jitter.moved && jitter.page == 0)
precondition(!jitter.isSearchTap(inside: true, duration: 0.12))
precondition(LCHomeScrub.scale(dot: 3, current: 0) < LCHomeScrub.scale(dot: 2, current: 0))
precondition(LCHomeScrub.scale(dot: 0, current: 3) == LCHomeScrub.scale(dot: 3, current: 0))
precondition(LCHomeScrub.offset(0) == 0 && LCHomeScrub.offset(600) <= 17)
precondition(LCHomeScrub.offset(-75) == -LCHomeScrub.offset(75))
for w: CGFloat in [320, 375, 390, 393, 402, 414, 428, 430, 440] {
    let a = LCHomeDockMetrics(width: w, safeBottom: 34, compact: false)
    let b = LCHomeDockMetrics(width: w, safeBottom: 34, compact: false, style: .glass)
    precondition(a.height + 2 * a.gap == b.height + 2 * b.gap)
    precondition(a.bottomPadding == b.bottomPadding && b.width < w && b.icon >= a.icon)
    for dock in [a, b] {
        let margin = dock.gridMargin(screenWidth: w)
        let grid = LCHomeLayout(width: w - margin * 2, height: 565, large: false, names: true)
        precondition(grid.columns == 4 && grid.rows == 6)
        precondition(abs((w - 2 * margin) - (dock.width - 2 * dock.inset)) <= 2)
    }
}
print("OK: bar gestures, thresholds, RTL, edge resistance, both Dock styles and grid capacity")

// Test the hand-off between tracking and Core Animation in page units.
// Vary density and direction without a display or a fixed timer step.
private func checkCoasting() {
    let edge = LCHomePan(start: 0, count: 2)
    precondition(edge.destination(position: 0.21, velocity: 0) == 0)
    precondition(edge.destination(position: 0.21, velocity: 2.4) == 1)
    precondition(edge.destination(position: 0.69, velocity: -2.4) == 0)
    precondition(edge.destination(position: 0.69, velocity: 0) == 1)
    let elastic = edge.position(delta: -0.5)
    precondition(elastic < 0 && elastic > -0.2)
    precondition(LCHomePan(start: elastic, count: 2).position(delta: 0) == elastic)
    // Interrupt a rightward and leftward coast mid-frame. No snap to a
    // previously committed target, even on the first frame of a new pan.
    for start: CGFloat in [0.28, 0.74, 1.58, 2.2, 2.98] {
        let interrupt = LCHomePan(start: start, count: 4)
        precondition(interrupt.position(delta: 0) == start)
        precondition(interrupt.destination(position: start, velocity: -5) == Int(start.rounded(.down)))
        precondition(interrupt.destination(position: start, velocity: 5) == Int(start.rounded(.up)))
    }
    var checks = 0
    for count in [1, 2, 4, 17] {
        for page in 0..<count {
            let pan = LCHomePan(start: CGFloat(page), count: count)
            for x in -18...18 {
                let position = pan.position(delta: CGFloat(x) / 16)
                for speed: CGFloat in [-10, -3, -1.5, 0, 0.8, 2.4, 8] {
                    let end = pan.destination(position: position, velocity: speed)
                    precondition((0..<count).contains(end) && abs(end - page) <= 1)
                    let distance = CGFloat(end) - position
                    let curve = LCHomeCoast(distance: distance, velocity: speed)
                    precondition((0.105...0.350).contains(curve.duration))
                    precondition(curve.x1 > 0 && curve.x1 < curve.x2 && curve.x2 < 1 && (0...1).contains(curve.y1))
                    if abs(distance) >= 0.01 && speed * distance > 0 {
                        let slope = Double(curve.y1 / curve.x1)
                        precondition(abs(slope - min(16, Double(speed / distance) * curve.duration)) < 0.0001)
                    }
                    checks += 1
                }
            }
        }
    }
    // Invert the cubic by distance. The recording doesn't show finger lift,
    // so compare visible positions on the grid, not the entire touch time.
    func elapsed(_ curve: LCHomeCoast, fraction: Double) -> Double {
        func cubic(_ t: Double, _ a: Double, _ b: Double) -> Double {
            let u = 1 - t
            return 3 * u * u * t * a + 3 * u * t * t * b + t * t * t
        }
        var lo = 0.0, hi = 1.0
        for _ in 0..<32 {
            let t = (lo + hi) / 2
            if cubic(t, Double(curve.y1), 1) < fraction { lo = t } else { hi = t }
        }
        return curve.duration * cubic(hi, Double(curve.x1), Double(curve.x2))
    }
    let turns: [(Double, Double)] = [(0.50, 2.7), (0.54, 3.8), (0.65, 3.4), (0.70, 3.8),
                                     (0.77, 4), (0.82, 3.2), (0.85, 5.5), (0.90, 7)]
    for (remaining, speed) in turns {
        for sign in [-1.0, 1.0] {
            let curve = LCHomeCoast(distance: CGFloat(sign * remaining), velocity: CGFloat(sign * speed))
            let halfway = elapsed(curve, fraction: 1 - 0.50 / remaining)
            for (travel, reference) in [(0.80, 0.070), (0.90, 0.110), (0.95, 0.143), (0.99, 0.193)] {
                let end = elapsed(curve, fraction: 1 - (1 - travel) / remaining)
                precondition(abs(end - halfway - reference) < 0.012)
                for hz in [60.0, 90.0, 120.0] {
                    let sampled = (ceil(end * hz) - ceil(halfway * hz)) / hz
                    precondition(abs(sampled - reference) < 0.012 + 1 / hz)
                }
            }
        }
    }
    print("OK: 16 page turns at four checkpoints, sampled at 60, 90 and 120 Hz")
    for maximum in [60, 80, 90, 120, 144] {
        for active in [true, false] {
            for low in [true, false] {
                for hot in [true, false] {
                    let peak = LCHomeCoast.peak(maximum: maximum, active: active, lowPower: low, hot: hot)
                    precondition(peak == (active && !low && !hot && maximum > 60 ? min(maximum, 120) : 0))
                }
            }
        }
    }
    print("OK: \(checks) release curves, reversals, interruptions and refresh policy")
}
checkCoasting()


struct Sample {
    let path: String
    let name: String
    let hidden: Bool
}

let catalog = [
    Sample(path: "local/com.example.A:1", name: "Fotografias", hidden: false),
    Sample(path: "local/com.example.A:2", name: "Fotografias", hidden: false),
    Sample(path: "shared/com.example.A:2", name: "Fotografias", hidden: false),
    Sample(path: "local/private:1", name: "Private", hidden: true),
    Sample(path: "local/\u{1F3B5}:1", name: "Música", hidden: false)
]
let a = catalog[0].path, b = catalog[1].path, c = catalog[2].path, secret = catalog[3].path
let music = catalog[4].path
let saved = LCHomeDock.encode([b, secret, a, "uninstalled"])
func content(_ query: String? = nil, saved: String = saved, showDock: Bool = true) -> LCHomeContent<Sample> {
    LCHomeContent(catalog, saved: saved, query: query ?? "", searching: query != nil, showDock: showDock,
                  visibleID: { $0.hidden ? nil : $0.path }, matches: { app, term in
        precondition(!app.hidden)
        return app.name.localizedStandardContains(term) || app.path.localizedStandardContains(term)
    })
}
precondition(content().grid.map(\.id) == [c, music])
precondition(content().dock.map(\.id) == [b, a])
precondition(content("").grid.count == 4)
precondition(content("  FoTo ").grid.map(\.id) == [a, b, c])
precondition(content("example.A").grid.map(\.id) == [a, b, c])
precondition(content("private").grid.isEmpty)
precondition(content("Música").grid.map(\.id) == [music])
precondition(content(saved: "invalid").dock.isEmpty)
precondition(content(saved: LCHomeDock.encode([a, a, b])).pins == [a, b])
let full = [a, b, c, music]
precondition(content(saved: LCHomeDock.encode(full)).grid.isEmpty)
precondition(content(saved: LCHomeDock.encode(full)).pins == full)
precondition(LCHomeDock.toggling("extra", in: full) == full)
precondition(LCHomeDock.toggling(music, in: full) == [a, b, c])
precondition(LCHomeDock.toggling(music, in: [a, b, c]) == full)
print("OK: \(combinations) page layouts, search, hidden apps, duplicate installs, Dock persistence and capacity")

let disabled = content(showDock: false)
precondition(disabled.dock.isEmpty && disabled.grid.map(\.id) == full)
precondition(disabled.pins == [b, a])
precondition(content(saved: LCHomeDock.encode(disabled.pins)).dock.map(\.id) == [b, a])
precondition(content("private", showDock: false).grid.isEmpty)
precondition(content("Foto", showDock: false).grid.map(\.id) == [a, b, c])
for pins in [[], [music], [b, a], full, full.reversed().map { $0 }] {
    let encoded = LCHomeDock.encode(pins)
    let hidden = content(saved: encoded, showDock: false)
    let restored = content(saved: LCHomeDock.encode(hidden.pins))
    precondition(hidden.grid.map(\.id) == full && restored.dock.map(\.id) == pins)
    precondition(Set(restored.grid.map(\.id) + restored.dock.map(\.id)) == Set(full))
}
for setting in [false, true] {
    precondition(LCLaunchPolicy.multitask(preference: nil, global: setting, classicMode: 0) == setting)
    for preference in [false, true] {
        precondition(LCLaunchPolicy.multitask(preference: preference, global: setting, classicMode: 0) == preference)
        precondition(!LCLaunchPolicy.multitask(preference: preference, global: setting, classicMode: 1))
    }
    precondition(!LCLaunchPolicy.multitask(preference: nil, global: setting, classicMode: 2))
}
precondition(LCDeviceProfile(saved: nil) == .real)
precondition(LCDeviceProfile(saved: "invalid") == .real)
precondition(LCDeviceProfile(saved: "iPhone19,7").name == "iPhone 18 Pro Max")
for device in LCDeviceProfile.allCases {
    precondition(LCDeviceProfile(saved: device.rawValue) == device)
    precondition((device.name == nil) == (device == .real))
}
print("OK: Dock off and restored, multitasking overrides, classic mode and device profiles")

// Real on-disk fixtures, with a second installation and unrelated container data.
func verifyLocalProfiles() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    let file = dir.appendingPathComponent("LCAppInfo.plist")
    let store = LCDeviceProfileStore(file: file)
    let other = LCDeviceProfileStore(file: dir.appendingPathComponent("Second.plist"))
    let profiles = Array(LCDeviceProfile.allCases.dropFirst())
    precondition(profiles.count == 27 && profiles == LCDeviceProfile.groups.flatMap { $0.options })
    precondition(Set(profiles.compactMap { $0.menuName }).count == profiles.count)
    precondition(LCDeviceProfile(saved: "iPhone19,3").name == LCDeviceProfile.proMax18.name)
    let data: [String: Any] = ["LCDataUUID": "test", "containers": [["name": "Teste", "n": 2]],
                               "localData": Data([0, 7, 42]), "isLocked": true]
    func write(_ value: Any, _ target: URL, _ format: PropertyListSerialization.PropertyListFormat = .binary) throws {
        let bytes = try PropertyListSerialization.data(fromPropertyList: value, format: format, options: 0)
        try bytes.write(to: target)
    }
    func expect(_ expected: LCDeviceProfile, in store: LCDeviceProfileStore) throws {
        let actual = try store.read()
        precondition(actual == expected)
    }
    func expectFailure(_ action: () throws -> Void) {
        do { try action() } catch { return }
        fatalError("Expected the profile check to fail")
    }
    expectFailure { try store.save(.proMax18, replacing: .real) }
    precondition(!FileManager.default.fileExists(atPath: file.path))
    try write(data, other.file)
    for format in [PropertyListSerialization.PropertyListFormat.binary, .xml] {
        try write(data, file, format)
        try expect(.real, in: store)
        var current = LCDeviceProfile.real
        for profile in profiles {
            try store.save(profile, replacing: current)
            try expect(profile, in: LCDeviceProfileStore(file: file))
            try expect(.real, in: other)
            current = profile
        }
        try store.save(.real, replacing: current)
        try expect(.real, in: store)
        let result = try PropertyListSerialization.propertyList(from: Data(contentsOf: file), options: [], format: nil)
        precondition(NSDictionary(dictionary: data).isEqual(result))
    }
    try store.save(.proMax18, replacing: .real)
    expectFailure { try store.save(.pro17, replacing: .real) }
    try expect(.proMax18, in: store)
    try store.save(.proMax18, replacing: .proMax18)
    for invalid in ["iPhone99,1" as Any, NSNumber(value: 7), "iPhone19,7\0other" as Any] {
        var test = data
        test[LCDeviceProfileStore.key] = invalid
        try write(test, file)
        expectFailure { _ = try store.read() }
        expectFailure { try store.save(.air, replacing: .real) }
        try store.save(.real, replacing: .real)
        try expect(.real, in: store)
    }
    for broken in [Data(), Data("not a plist".utf8)] {
        try broken.write(to: file)
        expectFailure { try store.save(.proMax18, replacing: .real) }
        let untouched = try Data(contentsOf: file)
        precondition(untouched == broken)
    }
    try write(["unexpected"], file)
    expectFailure { try store.save(.real, replacing: .real) }
    print("OK: 27 profiles, XML and binary settings, reset, app isolation, conflicts and corrupt input")
}
try verifyLocalProfiles()

// The same display name, different installations, a shared copy and a hidden app.
var arrangement = LCHomePlacement(visible: Set(full), savedFolders: "[]", savedPins: saved)
arrangement.group(a, onto: b, defaultName: "Pasta")
let folderID = arrangement.folders[0].id
precondition(arrangement.folders[0].members == [b, a] && arrangement.pins == [folderID])
arrangement.group(music, onto: folderID, defaultName: "Ignored")
arrangement.rename(folderID, to: "   Jogos 🎲   ")
let persisted = arrangement.encoded
let restored = LCHomePlacement(visible: Set(full), savedFolders: persisted, savedPins: LCHomeDock.encode(arrangement.pins))
precondition(restored == arrangement && restored.folders[0].name == "Jogos 🎲")
arrangement.group(a, onto: a, defaultName: "No")
arrangement.group(b, onto: c, defaultName: "No")
arrangement.group(c, onto: music, defaultName: "No")
arrangement.group(secret, onto: folderID, defaultName: "No")
arrangement.group(folderID, onto: c, defaultName: "No")
arrangement.rename(folderID, to: "  ")
precondition(restored == arrangement)
func folderContent(_ term: String? = nil, dock: Bool = true) -> LCHomeContent<Sample> {
    LCHomeContent(catalog, saved: LCHomeDock.encode([folderID]), query: term ?? "", searching: term != nil,
                  showDock: dock, folders: persisted,
                  visibleID: { $0.hidden ? nil : $0.path }, matches: { $0.name.contains($1) })
}
precondition(folderContent().dock.map(\.id) == [folderID] && folderContent().grid.map(\.id) == [c])
precondition(folderContent(dock: false).grid.map(\.id) == [folderID, c])
precondition(folderContent("Foto").grid.map(\.id) == [a, b, c])
precondition(folderContent("Private").grid.isEmpty)
arrangement.takeOut(a)
precondition(arrangement.folders[0].members == [b, music])
arrangement.takeOut(b)
precondition(arrangement.containing(music)?.name == "Jogos 🎲" && arrangement.pins == [folderID])
precondition(LCHomePlacement(visible: Set(full), saved: arrangement.saved) == arrangement)
arrangement.takeOut(music)
precondition(arrangement.folders.isEmpty && arrangement.pins.isEmpty)
let reduced = LCHomePlacement(visible: [a,c], savedFolders: persisted, savedPins: LCHomeDock.encode([folderID]))
precondition(reduced.folders.isEmpty && reduced.pins == [a])
var ungroup = restored
ungroup.dissolve(folderID)
precondition(ungroup.pins.isEmpty && ungroup.folders.isEmpty)
var repin = restored
repin.togglePin(a)
precondition(repin.containing(a) == nil && repin.pins == [folderID,a])
let corrupt = LCHomePlacement(visible: Set(full), savedFolders: "oops", savedPins: "[]")
precondition(corrupt.folders.isEmpty)
for offset in 0..<32 {
    let ids = (0..<40).map { "local/" + String($0) }
    var state = LCHomePlacement(visible: Set(ids), savedFolders: "[]", savedPins: "[]")
    for step in 0..<120 {
        let id = ids[(step * 7 + offset) % ids.count]
        let target = ids[(step * 3 + 1) % ids.count]
        switch step % 7 {
        case 0,1,2: state.group(id, onto: target, defaultName: "Group")
        case 3: state.togglePin(id)
        case 4: state.takeOut(id)
        case 5: if let folder = state.folders.first { state.group(id, onto: folder.id, defaultName: "A") }
        default: if let folder = state.folders.last { state.dissolve(folder.id) }
        }
        let board = LCHomeContent(ids, saved: LCHomeDock.encode(state.pins), query: "", searching: false,
                                  folders: state.encoded, visibleID: { $0 }, matches: { _, _ in true })
        precondition(board.placement == state && board.dock.count <= 4)
        let flattened = (board.grid + board.dock).flatMap { item -> [String] in
            switch item {
            case .app(let app): return [app.id]
            case .folder(let folder, let apps):
                precondition(!folder.members.isEmpty && folder.members == apps.map(\.id))
                return folder.members
            }
        }
        precondition(flattened.count == ids.count && Set(flattened) == Set(ids))
    }
}
print("OK: 3840 folder operations, Dock, search, restore, rename, ungroup, hidden and duplicate apps")

var hosts = LCHostSessions()
precondition(hosts.connectMain("main", connected: ["main"]))
precondition(hosts.connectMain("main", connected: ["main", "guest"]))
precondition(!hosts.connectMain("duplicate", connected: ["main", "duplicate"]))
hosts.connectGuest("A", to: "guest")
hosts.connectGuest("B", to: "second")
for _ in 0..<100 {
    precondition(hosts.connectMain("main", connected: []))
    hosts.connectGuest("A", to: "guest")
}
precondition(hosts.discard("duplicate") == nil && hosts.main == "main")
hosts.connectGuest("A", to: "reconnected")
precondition(hosts.discard("guest") == nil)
precondition(hosts.discard("reconnected") == "A")
precondition(hosts.discard("reconnected") == nil)
hosts.ended("B")
precondition(hosts.discard("second") == nil)
precondition(hosts.connectMain("new", connected: ["new"]))
precondition(hosts.discard("main") == nil && hosts.main == "new")
print("OK: scene reconnection, duplicate launch, independent windows, stale discard")

// Exiting edit mode must clear both components at every phase, including
// a second edit cycle and a resume at a much later display timestamp.
do {
    for seed in UInt(0)..<256 {
        var changed = false
        for frame in 0..<90 {
            let time = 806_000_000.0 + Double(frame) / 120
            let pose = LCHomeRock(moving: true, seed: seed, time: time)
            precondition(abs(pose.degrees) <= 2.08 && abs(pose.rise) <= 0.46)
            if abs(pose.degrees) > 2 && abs(pose.rise) > 0.10 { changed = true }
            let still = LCHomeRock(moving: false, seed: seed, time: time)
            precondition(still.degrees == 0 && still.rise == 0)
        }
        precondition(changed)
    }
    let box = CGRect(x: 107, y: 58, width: 62, height: 62)
    for i in 0..<9 {
        let a = LCHomeFolderMotion.thumbnail(i, in: box, rtl: false)
        let b = LCHomeFolderMotion.thumbnail(i, in: box, rtl: true)
        precondition(box.contains(a) && box.contains(b) && a.midY == b.midY)
        precondition(abs((a.midX + b.midX) / 2 - box.midX) < 0.01)
    }
    for sign: CGFloat in [-1, 1] {
        let id = "folder/test"
        func hover(_ x: CGFloat, _ y: CGFloat, _ active: Bool) -> LCHomeDrop? {
            LCHomeDrop.resolve(source: "A", from: .grid, onto: id, in: .grid,
                               fraction: 0.5 + sign * x, dy: sign * y, hovering: active)
        }
        let touch = CGPoint(x: box.midX + sign * box.width * 0.50, y: box.midY + 5)
        let grip = CGPoint(x: 50 + sign * box.width * 0.35, y: 120)
        let center = LCHomeFolderMotion.center(origin: CGPoint(x: 50, y: 120), start: grip, touch: touch)
        precondition(hover(abs(center.x - box.midX) / box.width, 0, false) == .group(id))
        precondition(hover(abs(touch.x - box.midX) / box.width, 0, false) != .group(id))
        precondition(center.y == box.midY)
        precondition(hover(0.31, 0.38, false) == .group(id))
        precondition(hover(0.39, 0.45, false) != .group(id))
        precondition(hover(0.39, 0.45, true) == .group(id))
        precondition(hover(0.45, 0, true) != .group(id))
        precondition(hover(0, 0.6, true) != .group(id))
    }
    precondition(LCHomeFolderMotion.close < LCHomeFolderMotion.open)
    precondition(LCHomeFolderMotion.vacancy < LCHomeFolderMotion.hover)
    print("OK: 23040 motion and stop samples, folder thumbnail geometry and center hysteresis")
}

// Move entire folders, insert apps into gaps and move members across pages.
// Model the visible hole independently of animation and view recycling.
do {
    let ids = (0..<13).map { "app\($0)" }
    let slots = LCHomeSlots(ids: ids, columns: 4, rowHeight: 103, side: 62, inset: 20,
                            top: 14, suffix: ["add", "more"])
    let rect = CGRect(x: 0, y: 58, width: 400, height: 575)
    var checks = 0
    for source in ids {
        for target in ids where source != target {
            for edge: LCHomeEdge in [.before, .at, .after] {
                let shown = slots.inserting(source, near: target, edge: edge, fromEarlierPage: false)
                var placement = LCHomePlacement(visible: Set(ids), savedFolders: "[]", savedPins: "[]")
                placement.drop(source, action: .move(.grid, target, edge), roots: ids,
                               showDock: true, defaultName: "Unused")
                precondition(shown == placement.order && shown.count == ids.count && Set(shown) == Set(ids))
                for rtl in [true, false] {
                    let shifts = slots.offsets(for: shown, source: source, in: rect, rtl: rtl)
                    precondition(shifts[source] == nil && shifts["add"] == nil && shifts["more"] == nil)
                    for (i, id) in ids.enumerated() where id != source {
                        let shift = shifts[id] ?? .zero
                        let start = slots.frame(i, in: rect, rtl: rtl)
                        let end = slots.frame(shown.firstIndex(of: id)!, in: rect, rtl: rtl)
                        precondition(start.offsetBy(dx: shift.width, dy: shift.height) == end)
                    }
                    let origins = slots.groupOffsets(displayed: shown, source: source, target: target,
                                                     earlier: false, in: rect, rtl: rtl)
                    let final = ids.filter { $0 != source } + slots.suffix
                    let before = shown + slots.suffix
                    for (i, id) in final.enumerated() where id != target {
                        let shift = origins[id] ?? .zero
                        let start = slots.frame(before.firstIndex(of: id)!, in: rect, rtl: rtl)
                        let end = slots.frame(i, in: rect, rtl: rtl)
                        precondition(end.offsetBy(dx: shift.width, dy: shift.height) == start)
                    }
                    checks += 1
                }
            }
        }
    }
    precondition(slots.inserting("previous", near: ids[4], edge: .at, fromEarlierPage: true)[4] == "previous")
    var state = LCHomePlacement(visible: Set(ids), savedFolders: "[]", savedPins: "[]")
    state.group(ids[1], onto: ids[0], defaultName: "A")
    state.group(ids[3], onto: ids[2], defaultName: "B")
    let a = state.folders[0].id, b = state.folders[1].id
    let roots = [a,b] + Array(ids.dropFirst(4))
    let original = state
    // Reproduce a diagonal exit onto the right edge of the fourth cell.
    let firstRow = LCHomeSlots(ids: roots, columns: 4, rowHeight: 96, side: 62, inset: 20)
    let gap = firstRow.inserting(ids[0], near: roots[3], edge: .before, fromEarlierPage: false)
    precondition(gap[3] == ids[0])
    let edge = LCHomeSlots.boundary(fraction: 0.95)!
    precondition(edge == .after)
    let after = firstRow.inserting(ids[0], near: roots[3], edge: edge, fromEarlierPage: false)
    state.drop(ids[0], action: .move(.grid, roots[3], edge), roots: roots, showDock: true, defaultName: "")
    precondition(after[4] == ids[0] && state.order[4] == ids[0])
    state = original
    state.drop(ids[0], action: .group(a), roots: roots, showDock: true, defaultName: "")
    precondition(state == original)
    state.drop(ids[0], action: .move(.grid, ids[6], .after), roots: roots, showDock: true, defaultName: "")
    precondition(Array(state.order.prefix(6)) == [a, b, ids[4], ids[5], ids[6], ids[0]])
    precondition(state.folders.count == 2 && state.containing(ids[0]) == nil)
    precondition(state.containing(ids[1])?.id == a && state.containing(ids[1])?.name == "A")
    state = LCHomePlacement(visible: Set(ids), saved: state.saved)
    precondition(state.containing(ids[1])?.members == [ids[1]])
    state.drop(ids[1], action: .takeOut(a), roots: state.order, showDock: true, defaultName: "")
    precondition(state.order.first == ids[1] && !state.order.contains(a) && state.folders.count == 1)
    state = original
    state.drop(ids[1], action: .group(b), roots: roots, showDock: true, defaultName: "")
    precondition(state.folders.count == 2 && state.containing(ids[1])?.members == [ids[2], ids[3], ids[1]])
    precondition(state.order == roots)
    state.drop(ids[0], action: .move(.grid, a, .after), roots: roots, showDock: true, defaultName: "")
    precondition(state.order == [ids[0], b] + Array(ids.dropFirst(4)) && state.folders.count == 1)
    state = original
    for id in ids[5..<9] { state.togglePin(id) }
    let full = state
    state.drop(ids[1], action: .move(.dock, ids[5], .before), roots: roots, showDock: true, defaultName: "")
    precondition(state == full)
    print("OK: \(checks) live reorder projections, folder extraction, regrouping and full Dock")
}

let allIDs = (0..<48).map { "local/test-\($0)" }
func homeBoard(_ state: LCHomeSavedLayout, showDock: Bool = true) -> LCHomeContent<String> {
    LCHomeContent(allIDs, layout: state, query: "", searching: false, showDock: showDock,
                  visibleID: { $0 }, matches: { _, _ in true })
}
var manual = LCHomePlacement(visible: Set(allIDs), savedFolders: "[]", savedPins: "[]")
manual.group(allIDs[1], onto: allIDs[0], defaultName: "Games")
manual.group(allIDs[3], onto: allIDs[2], defaultName: "Travel")
let folderA = manual.folders[0].id, folderB = manual.folders[1].id
func move(_ id: String, _ target: String?, _ zone: LCHomeZone, _ edge: LCHomeEdge) {
    manual.move(id, to: zone, near: target, edge: edge, roots: homeBoard(manual.saved).roots)
}
precondition(LCHomeDrop.resolve(source: folderA, from: .grid, onto: folderB, in: .grid, fraction: 0.5) == .move(.grid, folderB, .at))
precondition(LCHomeDrop.resolve(source: allIDs[5], from: .grid, onto: folderB, in: .grid, fraction: 0.25) == .group(folderB))
precondition(LCHomeDrop.resolve(source: allIDs[4], from: .grid, onto: allIDs[5], in: .grid, fraction: 0.09) == .move(.grid, allIDs[5], .before))
precondition(LCHomeDrop.resolve(source: allIDs[4], from: .grid, onto: allIDs[5], in: .grid, fraction: 0.88) == .move(.grid, allIDs[5], .after))
precondition(LCHomeDrop.resolve(source: allIDs[1], from: .folder(folderA), onto: allIDs[2], in: .folder(folderB), fraction: 0.5) == nil)
precondition(LCHomeDrop.resolve(source: folderA, from: .grid, onto: folderA, in: .grid, fraction: 0.5) == nil)
move(folderA, folderB, .grid, .at)
precondition(homeBoard(manual.saved).grid.prefix(2).map(\.id) == [folderB, folderA])
move(allIDs[40], folderA, .grid, .before)
precondition(homeBoard(manual.saved).grid.prefix(3).map(\.id) == [folderB, allIDs[40], folderA])
move(folderA, allIDs[25], .grid, .after)
let currentOrder = homeBoard(manual.saved).roots
precondition(currentOrder[currentOrder.firstIndex(of: allIDs[25])! + 1] == folderA)
for id in allIDs[6..<16] { manual.group(id, onto: folderA, defaultName: "Unused") }
let beforeTitle = homeBoard(manual.saved).roots
move(allIDs[0], allIDs[15], .folder(folderA), .after)
precondition(manual.folders.first?.members.last == allIDs[0])
precondition(manual.folders.first?.members.first == allIDs[1])
precondition(homeBoard(manual.saved).roots == beforeTitle)
for i in 0..<40 {
    manual.rename(folderA, to: " New name \(i)   ")
    let decoded = LCHomeSavedLayout(folders: manual.encoded, pins: LCHomeDock.encode(manual.pins),
                                   order: String(decoding: try JSONEncoder().encode(manual.order), as: UTF8.self))
    precondition(homeBoard(decoded).roots == beforeTitle)
    precondition(homeBoard(decoded).placement == manual)
}
move(folderB, nil, .dock, .after)
move(folderA, folderB, .dock, .before)
precondition(homeBoard(manual.saved).dock.map(\.id) == [folderA, folderB])
move(folderB, folderA, .dock, .before)
precondition(manual.pins == [folderB, folderA])
for id in allIDs[16..<19] { move(id, nil, .dock, .after) }
precondition(manual.pins == [folderB, folderA, allIDs[16], allIDs[17]])
move(folderB, allIDs[40], .grid, .after)
precondition(!manual.pins.contains(folderB))
precondition(homeBoard(manual.saved, showDock: false).grid.map(\.id) == manual.order)
manual.dissolve(folderB)
let gridAfter = homeBoard(manual.saved).grid.map(\.id)
precondition(!gridAfter.contains(folderB) && gridAfter.contains(allIDs[2]) && gridAfter.contains(allIDs[3]))
let recovered = LCHomePlacement(visible: Set(allIDs), savedFolders: manual.encoded,
                                savedPins: "[]", savedOrder: #"["local/test-4", "missing", "local/test-4", "local/test-7"]"#)
precondition(recovered.order == [allIDs[4]])
print("OK: move folders and apps between pages and Dock, restore, rename, edge hit tests and invalid saved order")

for size in [CGSize(width: 320, height: 528), CGSize(width: 375, height: 627),
             CGSize(width: 390, height: 763), CGSize(width: 430, height: 839),
             CGSize(width: 768, height: 981), CGSize(width: 700, height: 343),
             CGSize(width: 568, height: 300)] {
    let m = LCHomeFolderMetrics(size: size)
    precondition(m.width <= size.width && m.top + m.height <= size.height)
    precondition(m.titleY - m.titleHeight / 2 >= 0 && m.titleY + m.titleHeight / 2 < m.top)
    precondition(m.verticalPadding + CGFloat(m.rows - 1) * m.rowHeight + m.side + 20 < m.height)
    if size.height > size.width { precondition(m.capacity == 9) }
    for n in [1, 2, 3, 9, 10, 13, 27, 45] {
        let list = Array(allIDs.prefix(n))
        let displayed = (0..<m.pages(for: n)).flatMap { m.slice(list, page: $0) }
        precondition(displayed == list)
    }
}
let small = LCHomeLayout(width: 351, height: 345, large: false, names: true)
let largeScreen = LCHomeLayout(width: 351, height: 632, large: false, names: true)
let rotatedPage = small.pageKeepingFirstItem(1, previousCapacity: largeScreen.capacity, count: allIDs.count)
precondition(small.slice(allIDs, page: rotatedPage).contains(allIDs[largeScreen.capacity]))
print("OK: fixed folder frames from 2 to 45 icons, three columns, paged order and rotation anchoring")

// Exercise the same Foundation implementation as the iOS app, using a fresh
// host directory and byte-for-byte snapshots of a separate guest app.
func appearanceChecks() throws {
    let fm = FileManager.default
    let base = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: base) }
    let root = base.appendingPathComponent("Library/Application Support")
    let guest = base.appendingPathComponent("Documents/Applications/Sample.app")
    let container = base.appendingPathComponent("Documents/Data/Application/Instance")
    try fm.createDirectory(at: guest, withIntermediateDirectories: true)
    try fm.createDirectory(at: container, withIntermediateDirectories: true)
    for file in ["Info.plist", "LCAppInfo.plist", "Sample", "LCAppIconLight.png", "LCAppIconDark.png"] {
        try Data(UUID().uuidString.utf8).write(to: guest.appendingPathComponent(file))
    }
    try Data("draft".utf8).write(to: container.appendingPathComponent("note"))
    func snapshot(_ dir: URL) throws -> [String: Data] {
        let files = try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        return try Dictionary(uniqueKeysWithValues: files.map { ($0.lastPathComponent, try Data(contentsOf: $0)) })
    }
    let before = try snapshot(guest)
    let documents = try snapshot(container)
    let store = LCHomeAppearanceStore(root: root)
    let a = LCHomeAppearance.key(bundleID: "org.test", path: "Sample.app", shared: false)!
    let b = LCHomeAppearance.key(bundleID: "org.test", path: "Sample_2.app", shared: false)!
    let c = LCHomeAppearance.key(bundleID: "org.test", path: "Sample.app", shared: true)!
    precondition(LCHomeAppearance.key(bundleID: "org.test", path: nil, shared: true) == nil)
    precondition(LCHomeAppearance.alias("\n   ", original: "Photo") == nil)
    precondition(LCHomeAppearance.alias(" Photo ", original: "Photo") == nil)
    precondition(LCHomeAppearance.alias(" Férias 👩‍💻 ", original: "Photo") == "Férias 👩‍💻")
    precondition(LCHomeAppearance.alias(String(repeating: "🍇", count: 71), original: "A")?.count == 60)
    let bytes = Data([1, 2, 3])
    try store.save(key: a, name: "Férias", icon: .png(bytes))
    let icon = store[a].icon!
    precondition(store.imageData(icon) == bytes && store[b] == LCHomeAppearance() && store[c] == LCHomeAppearance())
    try store.save(key: b, name: "../../Other", icon: .original)
    try store.save(key: a, name: nil, icon: .keep)
    let reload = LCHomeAppearanceStore(root: root)
    precondition(reload[a].name == nil && reload[a].icon == icon && reload[b].name == "../../Other")
    try reload.move(from: a, to: c)
    precondition(reload[a] == LCHomeAppearance() && reload[c].icon == icon && reload.imageData(icon) == bytes)
    do {
        try reload.save(key: c, name: "invalid", icon: .png(Data()))
        preconditionFailure("Accepted an invalid empty image")
    } catch { precondition(reload[c].name == nil && reload[c].icon == icon) }
    try reload.save(key: c, name: "Work", icon: .png(Data([4, 5])))
    let updated = reload[c].icon!
    precondition(updated != icon && reload.imageData(icon) == nil)
    try reload.save(key: c, name: "Work", icon: .original)
    precondition(reload.imageData(updated) == nil && reload[c].name == "Work")
    try reload.save(key: c, name: nil, icon: .original)
    precondition(LCHomeAppearanceStore(root: root)[c] == LCHomeAppearance())
    let folder = root.appendingPathComponent("LCHomeAppearance.v1")
    let index = folder.appendingPathComponent("index.plist")
    let entries = try fm.contentsOfDirectory(atPath: folder.path)
    precondition(entries == ["index.plist"])
    try Data("invalid".utf8).write(to: index)
    let bad = LCHomeAppearanceStore(root: root)
    precondition(bad[b] == LCHomeAppearance())
    do {
        try bad.save(key: b, name: "Lost", icon: .keep)
        preconditionFailure("Corrupt manifest was overwritten")
    } catch {
        let unchanged = try Data(contentsOf: index)
        precondition(unchanged == Data("invalid".utf8))
    }
    let after = try snapshot(guest)
    let afterDocuments = try snapshot(container)
    precondition(before == after && afterDocuments == documents)
    print("OK: appearance persistence, duplicate installs, local/shared moves, reset, invalid data and unchanged guest files")
}
try appearanceChecks()

// Two similar-looking extractions have different outcomes. A new edit
// starts with an empty set, including after relaunch or backgrounding.
do {
    let ids = (0..<18).map { "local/stack\($0)" }
    let old = LCHomeFolder(id: "folder/pair", name: "Pair", members: Array(ids.prefix(2)))
    let roots = [old.id] + Array(ids.dropFirst(2))
    let start = LCHomePlacement(visible: Set(ids), saved: .init(folders: [old], pins: [], order: roots))
    var edited: Set<String> = []
    var pair = start
    pair.dropStack([ids[1]], action: .takeOut(old.id), roots: roots, showDock: true, defaultName: "", edited: &edited)
    precondition(pair.folders.first?.members == [ids[0]])
    pair.dropStack([ids[0]], action: .takeOut(old.id), roots: pair.order, showDock: true, defaultName: "", edited: &edited)
    precondition(pair.folders.isEmpty && pair.order == ids)
    pair.dropStack([ids[1]], action: .group(ids[0]), roots: ids, showDock: true, defaultName: "Pair", edited: &edited)
    let fresh = pair.folders[0].id
    pair.dropStack([ids[1]], action: .takeOut(fresh), roots: pair.order, showDock: true, defaultName: "", edited: &edited)
    precondition(pair.folders.isEmpty && pair.order == ids)
    var added = start
    added.dropStack([ids[2]], action: .group(old.id), roots: roots, showDock: true, defaultName: "", edited: &edited)
    added.dropStack([ids[2]], action: .takeOut(old.id), roots: added.order, showDock: true, defaultName: "", edited: &edited)
    added.dropStack([ids[1]], action: .move(.grid, ids[2], .after), roots: added.order,
                    showDock: true, defaultName: "", edited: &edited)
    precondition(added.folders.isEmpty && added.order == [ids[0], ids[2], ids[1]] + Array(ids.dropFirst(3)))
    var group = start
    let stack = Array(ids[2...12])
    group.dropStack(stack, action: .group(old.id), roots: roots, showDock: true, defaultName: "", edited: &edited)
    precondition(group.folders.first?.members == Array(ids.prefix(13)))
    let unchanged = group
    group.dropStack([stack[1], stack[1]], action: .takeOut(old.id), roots: group.order,
                    showDock: true, defaultName: "", edited: &edited)
    precondition(unchanged == group)
    group.dropStack(stack, action: .takeOut(old.id), roots: group.order, showDock: true, defaultName: "", edited: &edited)
    precondition(group == start)
    edited.removeAll()
    group.dropStack([ids[0]], action: .takeOut(old.id), roots: group.order, showDock: true, defaultName: "", edited: &edited)
    precondition(group.folders.first?.members == [ids[1]])
    print("OK: established, new and extended folders, stack of eleven, cancellation and Done")
}

do {
    let scores = ["Mail", "Mailboxes", "Gmail", "Client"].map { LCHomeSearchRank.score($0, query: "mail") }
    precondition(scores == [0, 1, 2, 3])
    precondition(LCHomeSearchRank.score("Relógio", query: "relogio") == 0)
    print("OK: exact, prefix, partial and metadata search ranking")
}

do {
    let clock = LCHomeWidget(.clock)
    var moved = clock
    moved.column = 2
    moved.row = 2
    let month = LCHomeWidget(.calendar, size: .medium, page: 1)
    let big = LCHomeWidget(.world, size: .large)
    let list = LCHomeWidget.placing(moved, in: [clock, month, big])
    precondition(list == [moved, month, big])
    let data = try! JSONEncoder().encode(list + [clock])
    precondition(LCHomeWidget.decode(data) == list)
    // Old saves omit the optional city entirely. New city faces keep their
    // selected time zone and widget identity through edit, save and restore.
    var city = LCHomeWidget(.citySquare)
    city.cityIdentifier = "Atlantic/Azores"
    let combined = try! JSONEncoder().encode([city] + list)
    precondition(LCHomeWidget.decode(combined) == [city] + list)
    precondition(LCHomeWidget.cities.allSatisfy { TimeZone(identifier: $0) != nil })
    precondition(LCHomeWidget.decode(Data("broken".utf8)).isEmpty)
    var cases = 0
    for width: CGFloat in [65, 165, 296, 351, 390, 630, 975] {
        for height: CGFloat in [88, 215, 308, 505, 617, 921] {
            for large in [true, false] {
                let layout = LCHomeLayout(width: width, height: height, large: large, names: true)
                for apps in [0, 1, 12, 16, 20, 33, 99] {
                    let ids = Array(0..<apps)
                    for widgets in [[clock], list, [big, month, moved, LCHomeWidget(.digital, page: Int.max)]] {
                        let grid = LCHomeWidgetGrid(widgets, layout: layout, itemCount: apps)
                        let plan = LCHomePages(layout: layout, apps: apps, primary: true, searching: false, grid: grid)
                        let pages = Array(0..<plan.count)
                        precondition(grid.spots.count == widgets.count)
                        precondition(pages.flatMap { grid.slice(ids, page: $0) } == ids)
                        precondition(pages.flatMap { plan.commands(on: $0) } == [.add, .more])
                        for page in pages {
                            let cells = grid.free(page)
                            let filled = grid.spots.values.filter { $0.page == page }.flatMap { $0.indices(columns: layout.columns) }
                            precondition((filled + cells).sorted() == Array(0..<layout.capacity))
                            precondition(grid.slice(ids, page: page).count + plan.commands(on: page).count <= cells.count)
                        }
                        let rect = CGRect(x: 0, y: 30, width: width + 40, height: height)
                        for widget in widgets {
                            let spot = grid.spots[widget.id]!
                            for rtl in [true, false] {
                                let box = spot.frame(in: rect, layout: layout, margin: 20, top: 14, rtl: rtl)
                                let center = CGPoint(x: box.midX, y: box.midY)
                                let snap = LCHomeWidgetGrid.snap(widget, center: center, in: rect, layout: layout,
                                                                margin: 20, top: 14, page: spot.page, rtl: rtl)
                                precondition(snap.row == spot.row && snap.column == spot.column && snap.page == spot.page)
                            }
                        }
                        cases += 1
                    }
                }
            }
        }
    }
    print("OK: \(cases) widget layouts, app and command coverage, RTL drag targets and persistence")
}

do {
    let layout = LCHomeLayout(width: 360, height: 600, large: false, names: true)
    let hidden = LCHomePages(layout: layout, apps: 75, primary: true, searching: false, hidden: [0, 2, 8])
    precondition(hidden.visible == [1, 3] && hidden.physical(1) == 3 && hidden.physical(-1) == 1)
    precondition(hidden.commands(on: hidden.physical(1)) == [.add, .more])
    let shrunk = LCHomePages(layout: layout, apps: 4, primary: true, searching: false, hidden: [0, 2])
    precondition(shrunk.visible == [0])
    let widget = LCHomeWidget(.square)
    let rect = CGRect(x: 0, y: 0, width: 360, height: 600)
    func move(_ delta: CGFloat, from old: LCHomeWidget, page: Int = 0, rtl: Bool = false) -> LCHomeWidget {
        let offset = 90 * (1 + delta)
        let center = CGPoint(x: rtl ? 360 - offset : offset, y: layout.icon / 2 + layout.rowHeight * (0.5 + delta))
        return LCHomeWidgetGrid.snap(widget, center: center, in: rect, layout: layout,
                                     margin: 0, top: 0, page: page, rtl: rtl, previous: old)
    }
    for rtl in [true, false] {
        precondition(move(0.54, from: widget, rtl: rtl) == widget)
        let advanced = move(0.61, from: widget, rtl: rtl)
        precondition(advanced.column == 0 && advanced.row == 1)
        let otherSide = move(1.19, from: advanced, rtl: rtl)
        precondition(otherSide.column == 2 && otherSide.row == 1)
        precondition(move(0.90, from: otherSide, rtl: rtl) == otherSide)
        precondition(move(0.81, from: otherSide, rtl: rtl) == advanced)
        precondition(move(0.46, from: advanced, rtl: rtl) == advanced)
        precondition(move(0.39, from: advanced, rtl: rtl) == widget)
        precondition(move(1.04, from: widget, page: 1, rtl: rtl).column == 2)
    }
    var month = LCHomeWidget(.calendar, column: 1)
    let pair = [widget, month]
    let saved = LCHomeWidgetGrid(pair, layout: layout, itemCount: 12).resolved(pair)
    precondition(saved[1].column == 2 && saved[1].row == 0)
    month = saved[1]
    var moved = widget
    moved.row = 2
    let next = LCHomeWidget.placing(moved, in: saved)
    precondition(LCHomeWidgetGrid(next, layout: layout, itemCount: 12).resolved(next)[1] == month)
    print("OK: widget jitter rejection in both directions and across pages")
}

do {
    let phone = LCHomeLayout(width: 394, height: 640, large: false, names: true)
    var clock = LCHomeWidget(.cityDigital, column: 2)
    clock.cityIdentifier = "Europe/Lisbon"
    let month = LCHomeWidget(.calendar)
    var moved = clock
    moved.column = 0
    let pair = LCHomeWidget.placing(moved, in: [clock, month])
    precondition(pair[1].id == month.id && pair[1].column == 2 && pair[1].row == 0)
    precondition(month.accepts(moved) && !month.accepts(month) && !month.accepts(clock))
    precondition(!month.accepts(LCHomeWidget(.date, size: .medium)))
    precondition(!month.accepts(LCHomeWidget(.clock, page: 1)))
    let stack = moved.placing(on: month)
    precondition(stack.count == 2 && stack.index == 1 && stack.face == .cityDigital)
    let grid = LCHomeWidgetGrid([stack], layout: phone, itemCount: 19)
    precondition(grid.reserved == 4 && grid.free(0).prefix(2) == [2,3])
    let spot = grid.spots[stack.id]!
    let box = spot.frame(in: CGRect(x: 0, y: 0, width: 430, height: 640),
                         layout: phone, margin: 18, top: 14, rtl: false)
    precondition(abs(box.midX - 118) < 1 && abs(box.width - 170) < 2)
    for h: CGFloat in [640, 642, 648, 654] {
        let layout = LCHomeLayout(width: 394, height: h, large: false, names: true)
        let frame = spot.frame(in: CGRect(x: 0, y: 0, width: 430, height: h),
                               layout: layout, margin: 18, top: 14, rtl: false)
        precondition(abs(frame.width - 170) < 1 && frame.width == frame.height)
        precondition(frame.maxY + 25 <= 14 + 2 * layout.rowHeight)
    }
    let edge = CGPoint(x: box.midX + box.width * 0.32, y: box.midY)
    precondition(!spot.centered(edge, in: box, retaining: false))
    precondition(spot.centered(edge, in: box, retaining: true))
    let back = stack.turning(1)
    precondition(back.face == .calendar && back.cityIdentifier == nil && back.index == 0)
    precondition(back.turning(-1) == stack && back.turning(1) == stack)
    precondition(LCHomeWidget.decode(try! JSONEncoder().encode([back])) == [back])
    let remaining = stack.removingFront(in: [stack])
    precondition(remaining.count == 1 && remaining[0].face == .calendar && remaining[0].count == 1)
    let detached = back.removingFront(in: [back], detach: true)
    precondition(detached.count == 2 && detached[0].cityIdentifier == clock.cityIdentifier)
    precondition(detached[1].face == .calendar && detached[1].id != detached[0].id)
    precondition(LCHomeWidgetGrid(detached, layout: phone, itemCount: 19).reserved == 8)
    var full = stack
    for _ in 2..<10 { full = full.placing(on: LCHomeWidget(.clock)) }
    precondition(full.count == 10 && !full.accepts(LCHomeWidget(.simple)))
    print("OK: widget swaps, stack targets, rotation, city, persistence, split and removal")
}

do {
    precondition(LCHomeSearchRank.topCount(["Photos", "Phone", "Headphones"], query: "pho") == 2)
    precondition(LCHomeSearchRank.topCount(["Garden", "Glovo"], query: "g") == 1)
    let suite = "HomeHistoryTests." + UUID().uuidString
    let store = UserDefaults(suiteName: suite)!
    defer { store.removePersistentDomain(forName: suite) }
    let all = (0..<11).map { LCHomeItem(model: $0, id: "local/\($0)") }
    let now = Date(timeIntervalSince1970: 1_798_000_000)
    func add(_ id: String, _ ago: Double) {
        LCHomeLaunchHistory.record(id, at: now.addingTimeInterval(-ago), defaults: store)
    }
    func order(_ date: Date) -> [Int] {
        LCHomeLaunchHistory.suggestions(all, at: date, defaults: store).map(\.model)
    }
    precondition(order(now) == Array(0...7))
    let week = LCHomeLaunchHistory.week
    add("local/10", week)
    add("local/9", week - 1)
    add("local/8", 80)
    add("local/9", 60)
    add("local/8", 40)
    add("local/3", 5)
    add("shared/10", 2)
    add("shared/10", 1)
    precondition(order(now) == [8, 9, 3, 0, 1, 2, 4, 5])
    precondition(order(now.addingTimeInterval(1)) == [8, 3, 9, 0, 1, 2, 4, 5])
    add("local/6", -20)
    precondition(order(now) == [8, 3, 9, 0, 1, 2, 4, 5])
    precondition(order(now.addingTimeInterval(week + 25)) == Array(0...7))
    precondition(LCHomeLaunchHistory.suggestions(Array(all.prefix(3)), at: now, defaults: store).count == 3)
    print("OK: eight suggestions, exact 168-hour boundary, clock changes, privacy, recency and stable ties")
}

do {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0)!
    let noon = Date(timeIntervalSince1970: 43200)
    let before = LCHomeClockPhase(noon.addingTimeInterval(-0.25), calendar: cal)
    let after = LCHomeClockPhase(noon.addingTimeInterval(0.25), calendar: cal)
    precondition(abs(before.second - 59.75) < 0.00001 && abs(after.second - 0.25) < 0.00001)
    precondition(before.minute > 59.99 && after.minute < 0.01)
    precondition(before.hour > 11.99 && after.hour < 0.01)
    for hz in [60, 90, 120] {
        for i in 0..<(hz * 60) {
            let time = Double(i) / Double(hz)
            let sample = LCHomeClockPhase(noon.addingTimeInterval(time), calendar: cal)
            precondition(abs(Double(sample.second) - time) < 0.00001)
        }
    }
    print("OK: fractional hand phases at 60/90/120 Hz and simultaneous noon rollover")
}
