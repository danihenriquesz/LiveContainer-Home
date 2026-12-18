// Build with LCHomeLayout.swift. No simulator or test account required.
import Foundation

let widths: [CGFloat] = [0, 248, 296, 351, 366, 406, 480, 624, 720, 988, 1310]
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
