import XCTest
import UIKit

@MainActor
final class LauncherTests: XCTestCase {
    let app = XCUIApplication()
    var folder: XCUIElement { app.buttons["home.folder"].firstMatch }
    func tile(_ i: Int) -> XCUIElement { app.buttons["tile\(i)"].firstMatch }
    func start(_ args: [String] = []) {
        app.launchArguments = args
        app.launch()
        XCTAssertTrue(folder.waitForExistence(timeout: 12))
    }
    // Use the center of the actual control. Synthesizing a drag from an
    // accessibility element can choose the caption or a mini icon instead.
    func center(_ element: XCUIElement) -> XCUICoordinate {
        XCTAssertTrue(element.waitForExistence(timeout: 8))
        let frame = element.frame
        XCTAssertFalse(frame.isEmpty)
        return app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.midX, dy: frame.midY))
    }

    func picture(_ name: String, from screenshot: XCUIScreenshot? = nil) {
        let frame = XCTAttachment(screenshot: screenshot ?? XCUIScreen.main.screenshot())
        frame.name = name
        frame.lifetime = .keepAlways
        add(frame)
    }
    // A badge disappearing is not evidence that the icon stopped. Read
    // rendered pixels from fixed screen rectangles, not the accessibility
    // frames, which stay unchanged during a presentation-layer animation.
    private func rendered(_ boxes: [CGRect], from screenshot: XCUIScreenshot? = nil) -> [[UInt8]] {
        guard let screen = (screenshot ?? XCUIScreen.main.screenshot()).image.cgImage else {
            XCTFail("No screen image")
            return []
        }
        let scale = CGFloat(screen.width) / app.frame.width
        return boxes.map { box -> [UInt8] in
            let region = box.applying(CGAffineTransform(scaleX: scale, y: scale)).integral
            guard let icon = screen.cropping(to: region) else {
                XCTFail("Icon not visible")
                return []
            }
            var pixels = [UInt8](repeating: 0, count: 64 * 64)
            pixels.withUnsafeMutableBytes { bytes in
                let gray = CGContext(data: bytes.baseAddress, width: 64, height: 64, bitsPerComponent: 8,
                    bytesPerRow: 64, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
                XCTAssertNotNil(gray)
                gray?.draw(icon, in: CGRect(x: 0, y: 0, width: 64, height: 64))
            }
            return pixels
        }
    }

    private func assertAtRest(_ boxes: [CGRect], baseline: [[UInt8]]? = nil) {
        Thread.sleep(forTimeInterval: 0.34)
        let reference = baseline ?? rendered(boxes)
        for delay in [0.061, 0.137, 0.217] {
            Thread.sleep(forTimeInterval: delay)
            let now = rendered(boxes)
            XCTAssertEqual(now.count, boxes.count)
            for (index, pair) in zip(reference, now).enumerated() {
                let changed = zip(pair.0, pair.1).filter { abs(Int($0.0) - Int($0.1)) > 20 }.count
                XCTAssertLessThan(changed, 40, "Icon \(index) is still moving after editing")
            }
        }
    }

    func offPanel() {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.49, dy: 0.085)).tap()
    }

    func control(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "home." + id).firstMatch
    }

    // A short application-wide flick can finish before the first scroll
    // frame on a cold simulator. Pan between rows for most of the page width.
    func showLastPage() {
        let y = (folder.frame.maxY + 22) / app.frame.height
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.90, dy: y))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.10, dy: y))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.1)
        if !control("add").waitForExistence(timeout: 5), (control("search").value as? String) == "1 / 2" {
            app.swipeLeft()
        }
        XCTAssertTrue(control("add").waitForExistence(timeout: 6))
        XCTAssertEqual(control("search").value as? String, "2 / 2")
    }

    // Require a real touch to reach the intended menu. The simulator can
    // report isHittable == false on a SwiftUI Menu despite a successful tap.
    func checkMenuAtCenter(_ button: XCUIElement, action label: String) {
        XCTAssertTrue(app.frame.contains(button.frame))
        center(button).tap()
        let action = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
        guard action.waitForExistence(timeout: 8) else {
            picture("MissingCommand")
            XCTFail("No menu item named " + label)
            return
        }
        action.tap()
    }

    func editLook() {
        center(tile(2)).press(forDuration: 0.7)
        let item = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Name and icon")).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 8))
        item.tap()
        XCTAssertTrue(app.textFields["look.name"].waitForExistence(timeout: 8))
    }

    func testAppAppearance() {
        start(["-import", "-footer"])
        let frame = tile(2).frame
        editLook()
        XCTAssertTrue(app.buttons["look.resetIcon"].exists)
        let input = app.textFields["look.name"]
        input.tap()
        // Avoid a full-tree text search while the keyboard process starts.
        // Still type through the real keyboard and verify the persisted alias.
        Thread.sleep(forTimeInterval: 1.0)
        input.typeText("Orchard")
        picture("Editor")
        app.buttons["look.save"].tap()
        let renamed = app.buttons.matching(NSPredicate(format: "label == %@", "Orchard")).firstMatch
        XCTAssertTrue(renamed.waitForExistence(timeout: 8))
        XCTAssertEqual(tile(2).frame.midX, frame.midX, accuracy: 1)
        app.terminate()
        start(["-restore", "-footer"])
        XCTAssertTrue(renamed.waitForExistence(timeout: 8))
        picture("CustomApp")
        for term in ["Orchard", "Garden"] {
            control("search").tap()
            let query = control("searchField")
            XCTAssertTrue(query.waitForExistence(timeout: 6))
            query.typeText(term)
            XCTAssertTrue(renamed.waitForExistence(timeout: 5))
            XCTAssertTrue(tile(2).isHittable)
            control("cancelSearch").tap()
            XCTAssertTrue(folder.waitForExistence(timeout: 5))
        }
        editLook()
        app.buttons["look.resetName"].tap()
        app.buttons["look.resetIcon"].tap()
        app.buttons["look.cancel"].tap()
        XCTAssertTrue(renamed.waitForExistence(timeout: 5))
        editLook()
        app.buttons["look.resetName"].tap()
        app.buttons["look.resetIcon"].tap()
        app.buttons["look.save"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == %@", "Garden")).firstMatch.waitForExistence(timeout: 6))
        editLook()
        XCTAssertFalse(app.buttons["look.resetIcon"].exists)
        XCTAssertFalse(app.buttons["look.resetName"].exists)
        app.buttons["look.cancel"].tap()
    }

    func testHostIconOptions() {
        start(["-footer"])
        control("style").tap()
        let link = control("hostAppearance")
        XCTAssertTrue(link.waitForExistence(timeout: 8))
        link.tap()
        for name in ["AppIcon", "AppIconClassic", "AppIconGrey", "shortcut"] {
            let item = app.descendants(matching: .any).matching(identifier: "host." + name).firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 6), name)
        }
        picture("HostIcons")
    }

    func slideBar(_ distance: CGFloat) {
        let start = center(control("search"))
        start.press(forDuration: 0.24, thenDragTo: start.withOffset(CGVector(dx: distance, dy: 0)),
                    withVelocity: .slow, thenHoldForDuration: 0.22)
    }

    func testBarScrubbing() {
        start(["-four", "-light"])
        let search = control("search")
        XCTAssertEqual(search.value as? String, "1 / 4")
        picture("SearchRest")
        slideBar(60)
        picture("DotsRight")
        XCTAssertEqual(search.value as? String, "4 / 4")
        XCTAssertFalse(control("searchField").exists)
        XCTAssertTrue(control("more").waitForExistence(timeout: 5))
        slideBar(-19)
        XCTAssertEqual(search.value as? String, "3 / 4")
        slideBar(-60)
        picture("DotsLeft")
        XCTAssertEqual(search.value as? String, "1 / 4")
        XCTAssertTrue(folder.waitForExistence(timeout: 6))
        XCTAssertFalse(control("searchField").exists)
        Thread.sleep(forTimeInterval: 1.65)
        picture("SearchReturned")
        search.tap()
        XCTAssertTrue(control("searchField").waitForExistence(timeout: 6))
        control("cancelSearch").tap()
        XCTAssertEqual(search.value as? String, "1 / 4")
    }

    func testGlassFourPageScrub() {
        start(["-four", "-glass"])
        let search = control("search")
        slideBar(60)
        XCTAssertEqual(search.value as? String, "4 / 4")
        XCTAssertTrue(control("more").waitForExistence(timeout: 5))
        // A previous page animation must never take back ownership on idle.
        Thread.sleep(forTimeInterval: 1.65)
        XCTAssertEqual(search.value as? String, "4 / 4")
        slideBar(-60)
        XCTAssertEqual(search.value as? String, "1 / 4")
        XCTAssertTrue(folder.waitForExistence(timeout: 6))
        XCTAssertFalse(control("searchField").exists)
    }

    func testLongPressPageOverview() {
        start(["-four"])
        let search = control("search")
        center(search).press(forDuration: 0.84)
        XCTAssertTrue(control("done").waitForExistence(timeout: 5))
        XCTAssertFalse(control("searchField").exists)
        center(search).tap()
        let second = control("visible.1")
        XCTAssertTrue(second.waitForExistence(timeout: 5))
        picture("PageOverview")
        second.tap()
        control("preview.0").tap()
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertEqual(search.value as? String, "1 / 3")
        center(search).tap()
        XCTAssertTrue(second.waitForExistence(timeout: 5))
        second.tap()
        control("preview.1").tap()
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertEqual(search.value as? String, "2 / 4")
        control("done").tap()
    }

    func testOnePageBar() {
        start(["-one"])
        slideBar(55)
        XCTAssertFalse(control("searchField").exists)
        XCTAssertEqual(control("search").value as? String, "1 / 1")
        control("search").tap()
        XCTAssertTrue(control("searchField").waitForExistence(timeout: 5))
    }

    func testGlassChoice() {
        start(["-footer"])
        let oldFrame = tile(2).frame
        control("style").tap()
        let modern = app.buttons["iOS 26/27"].firstMatch
        XCTAssertTrue(modern.waitForExistence(timeout: 5))
        modern.tap()
        picture("Style")
        control("styleDone").tap()
        XCTAssertTrue(folder.waitForExistence(timeout: 6))
        XCTAssertEqual(tile(2).frame.midY, oldFrame.midY, accuracy: 1)
        XCTAssertEqual(control("search").value as? String, "1 / 2")
        app.terminate()
        start(["-restore", "-footer"])
        control("style").tap()
        XCTAssertTrue(modern.waitForExistence(timeout: 5))
        XCTAssertTrue(modern.isSelected)
        control("styleDone").tap()
        slideBar(32)
        XCTAssertEqual(control("search").value as? String, "2 / 2")
        XCTAssertTrue(control("more").waitForExistence(timeout: 6))
        slideBar(-32)
        XCTAssertTrue(folder.waitForExistence(timeout: 6))
        XCTAssertEqual(control("search").value as? String, "1 / 2")
        XCTAssertTrue(app.frame.contains(folder.frame))
        // A direct touch tests the visible folder after the strip settles,
        // without asking AX to scroll a non-scrolling Core Animation layer.
        center(folder).tap()
        XCTAssertTrue(control("folder.title").waitForExistence(timeout: 6))
        picture("GlassFolder")
    }

    func testPresetAfterPhoto() {
        start(["-glass", "-footer", "-light"])
        func wallpaper(_ theme: String) -> XCUIElement { control("wallpaper." + theme) }
        func choose(_ theme: String, previous: String) {
            let item = wallpaper(theme)
            XCTAssertTrue(item.waitForExistence(timeout: 6))
            // A physical tap away from the checkmark must work. VoiceOver
            // activation alone would miss a non-hittable Canvas regression.
            let frame = item.frame
            XCTAssertGreaterThan(frame.width, 30)
            let tap = app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: frame.minX + frame.width * 0.32, dy: frame.midY + 6))
            tap.tap()
            XCTAssertTrue(item.isSelected, theme)
            XCTAssertFalse(wallpaper(previous).isSelected, previous)
        }
        control("style").tap()
        XCTAssertTrue(wallpaper("photo").waitForExistence(timeout: 6))
        XCTAssertTrue(wallpaper("photo").isSelected)
        choose("tide", previous: "photo")
        choose("dusk", previous: "tide")
        choose("forest", previous: "dusk")
        choose("midnight", previous: "forest")
        picture("WallpaperChoice")
        control("styleDone").tap()
        app.terminate()
        start(["-footer", "-restore"])
        picture("WallpaperMidnight")
        control("style").tap()
        XCTAssertTrue(wallpaper("midnight").waitForExistence(timeout: 6))
        XCTAssertTrue(wallpaper("midnight").isSelected)
        choose("photo", previous: "midnight")
        control("styleDone").tap()
        picture("WallpaperRestored")
    }

    func testPhotoResume() {
        start(["-glass", "-optics", "-footer"])
        picture("PhotoBefore")
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5) || app.state == .runningBackgroundSuspended)
        app.activate()
        XCTAssertTrue(folder.waitForExistence(timeout: 8))
        picture("PhotoResume")
        app.terminate()
        start(["-restore", "-footer"])
        picture("PhotoCold")
        app.terminate()
        app.launchArguments = ["-restore", "-photoCheck"]
        app.launch()
        let result = app.staticTexts["photo.check"]
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline && result.label.hasPrefix("Waiting") {
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTAssertEqual(result.label, "OK")
    }

    func testPhotoPageRoundTrip() {
        start(["-glass", "-footer", "-optics", "-probe"])
        func counters() -> (reads: Int, moves: Int, coasts: Int) {
            let probe = app.descendants(matching: .any).matching(identifier: "motion.probe").firstMatch
            XCTAssertTrue(probe.waitForExistence(timeout: 6))
            let values = (probe.value as? String ?? "").split(separator: "/").compactMap { Int($0) }
            XCTAssertEqual(values.count, 3)
            return values.count == 3 ? (values[0], values[1], values[2]) : (-1, -1, -1)
        }
        // Wait for the injected wallpaper to finish loading before counting.
        Thread.sleep(forTimeInterval: 1.0)
        let before = counters()
        XCTAssertGreaterThan(before.reads, 0)
        let y = (folder.frame.maxY + 22) / app.frame.height
        for _ in 0..<2 {
            showLastPage()
            let left = app.coordinate(withNormalizedOffset: CGVector(dx: 0.10, dy: y))
            let right = app.coordinate(withNormalizedOffset: CGVector(dx: 0.90, dy: y))
            left.press(forDuration: 0.05, thenDragTo: right, withVelocity: .slow, thenHoldForDuration: 0.1)
            XCTAssertTrue(folder.waitForExistence(timeout: 6))
            XCTAssertEqual(control("search").value as? String, "1 / 2")
        }
        let after = counters()
        XCTAssertEqual(before.reads, after.reads, "A page change rebuilt the full app list")
        XCTAssertGreaterThanOrEqual(after.moves - before.moves, 4)
        XCTAssertGreaterThanOrEqual(after.coasts - before.coasts, 4, "Missing release animation on the live grid")
    }

    func testFlickAndReturn() {
        start(["-footer", "-probe"])
        let y = (folder.frame.maxY + 22) / app.frame.height
        func point(_ x: CGFloat) -> XCUICoordinate {
            app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
        }
        let start = tile(2).frame
        // Release while still on the same side of halfway.
        point(0.82).press(forDuration: 0.04, thenDragTo: point(0.61), withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertEqual(control("search").value as? String, "1 / 2")
        XCTAssertEqual(tile(2).frame.midX, start.midX, accuracy: 1)
        // Leave over a quarter of the page to travel after lift.
        point(0.84).press(forDuration: 0.04, thenDragTo: point(0.19), withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(control("add").waitForExistence(timeout: 5))
        XCTAssertEqual(control("search").value as? String, "2 / 2")
        XCTAssertTrue(app.frame.contains(control("add").frame))
        point(0.16).press(forDuration: 0.04, thenDragTo: point(0.81), withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(folder.waitForExistence(timeout: 5))
        XCTAssertEqual(control("search").value as? String, "1 / 2")
        XCTAssertEqual(tile(2).frame.midX, start.midX, accuracy: 1)
        let probe = app.descendants(matching: .any).matching(identifier: "motion.probe").firstMatch
        let counts = (probe.value as? String ?? "").split(separator: "/").compactMap { Int($0) }
        XCTAssertGreaterThanOrEqual(counts.last ?? 0, 3)
    }

    func testFramePreferencesInTwoWindows() {
        start(["-frameCheck"])
        let result = app.staticTexts["frame.check"]
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline && result.label.hasPrefix("Waiting") {
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTAssertEqual(result.label, "OK")
    }

    func testGlassTransmission() {
        start(["-glass", "-optics", "-footer"])
        let search = control("search")
        let right = control("settings")
        XCTAssertTrue(right.waitForExistence(timeout: 5))
        XCTAssertEqual(search.frame.height, 44, accuracy: 1)
        XCTAssertLessThan(search.frame.width, 90)
        XCTAssertEqual(search.frame.midX, app.frame.midX, accuracy: 1)
        XCTAssertLessThan(search.frame.maxY, right.frame.minY)
        XCTAssertEqual(right.frame.midX / app.frame.width, 0.83, accuracy: 0.015)
        XCTAssertTrue(search.isHittable)
        XCTAssertTrue(right.isHittable)
        Thread.sleep(forTimeInterval: 0.8)
        picture("GlassOptics")
        slideBar(32)
        XCTAssertEqual(search.value as? String, "2 / 2")
        picture("GlassOpticsDots")
        app.terminate()
        start(["-glass", "-light", "-footer"])
        Thread.sleep(forTimeInterval: 0.8)
        picture("GlassLight")
        control("search").tap()
        XCTAssertTrue(control("searchField").waitForExistence(timeout: 6))
    }

    func testGlassSwipe() {
        start(["-glass", "-footer"])
        picture("GlassHome")
        showLastPage()
        picture("GlassEnd")
        Thread.sleep(forTimeInterval: 1.6)
        picture("GlassIdle")
        control("search").tap()
        XCTAssertTrue(control("searchField").waitForExistence(timeout: 6))
        control("cancelSearch").tap()
        XCTAssertTrue(control("add").waitForExistence(timeout: 6))
        XCTAssertEqual(control("search").value as? String, "2 / 2")
    }

    func testDockAndPageControl() {
        start(["-footer"])
        let search = control("search")
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertEqual(search.frame.midX, app.frame.midX, accuracy: 1)
        XCTAssertLessThan(search.frame.width, 90)
        let sources = control("sources")
        let settings = control("settings")
        XCTAssertEqual(sources.frame.midX, folder.frame.midX, accuracy: 2)
        XCTAssertEqual(settings.frame.midX, tile(4).frame.midX, accuracy: 2)
        XCTAssertLessThan(search.frame.maxY, sources.frame.minY)
        for id in ["add", "more"] {
            let item = control(id)
            XCTAssertFalse(item.exists && item.isHittable)
        }
        picture("FirstScreen")
        showLastPage()
        let add = control("add")
        let more = control("more")
        XCTAssertGreaterThan(add.frame.midY, tile(36).frame.midY)
        XCTAssertLessThan(add.frame.midX, more.frame.midX)
        picture("LastScreen")
        checkMenuAtCenter(add, action: "Choose an IPA file")

        search.tap()
        let input = control("searchField")
        XCTAssertTrue(input.waitForExistence(timeout: 6))
        input.typeText("Garden")
        XCTAssertTrue(tile(2).waitForExistence(timeout: 4))
        XCTAssertFalse(add.exists)
        XCTAssertFalse(more.exists)
        picture("SearchResults")
        control("cancelSearch").tap()
        XCTAssertTrue(add.waitForExistence(timeout: 6))
        XCTAssertTrue(more.waitForExistence(timeout: 6))
        XCTAssertEqual(search.value as? String, "2 / 2")
        picture("AfterSearch")
        checkMenuAtCenter(more, action: "Full app list")
    }

    func testDropOnLastCommand() {
        start(["-footer"])
        showLastPage()
        let add = control("add")
        let more = control("more")
        // Drag past the last app. The commands must retain their slots.
        let first = add.frame
        let last = more.frame
        center(tile(25)).press(forDuration: 0.6, thenDragTo: center(more), withVelocity: .slow, thenHoldForDuration: 0.3)
        // The spring is still moving on some simulator frames at touch-up.
        // Wait for the same final position, keeping the 2 pt tolerance.
        let moved = tile(25)
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline && abs(moved.frame.midX - tile(29).frame.midX) > 2 {
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTAssertEqual(moved.frame.midX, tile(29).frame.midX, accuracy: 2)
        XCTAssertGreaterThan(moved.frame.midY, tile(28).frame.midY)
        XCTAssertEqual(first.midX, add.frame.midX, accuracy: 2)
        XCTAssertEqual(last.midY, more.frame.midY, accuracy: 2)
        picture("AfterReorder")
    }

    func testLastPageMenus() {
        start(["-footer", "-commandCheck"])
        showLastPage()
        // XCUIElement.tap() can try AXScrollToVisible on a Menu that's
        // already fully on screen. Exercise its real hit area and check the
        // command received by the host, including the second consecutive tap.
        for (command, name, label, result) in [
            ("add", "Add app", "Choose an IPA file", "installFile"),
            ("more", "More options", "Full app list", "list")
        ] {
            let item = control(command)
            XCTAssertTrue(item.waitForExistence(timeout: 5))
            XCTAssertTrue(item.isEnabled)
            XCTAssertEqual(item.label, name)
            checkMenuAtCenter(item, action: label)
            XCTAssertTrue(app.staticTexts["command." + result].waitForExistence(timeout: 5))
            XCTAssertEqual(control("search").value as? String, "2 / 2")
        }
    }

    func testPinnedDock() {
        start(["-pinned"])
        let pinned = tile(2).frame
        XCTAssertEqual(folder.frame.midY, pinned.midY, accuracy: 2)
        XCTAssertEqual(control("settings").frame.midY, pinned.midY, accuracy: 2)
        XCTAssertEqual(pinned.width, folder.frame.width, accuracy: 2)
        let space = app.frame.maxY - pinned.maxY
        XCTAssertGreaterThan(space, 30)
        XCTAssertLessThan(space, 53)
        picture("PinnedDock")
        folder.tap()
        XCTAssertTrue(tile(0).waitForExistence(timeout: 5))
        XCTAssertFalse(tile(2).exists)
        XCTAssertFalse(control("settings").exists)
        XCTAssertFalse(control("search").exists)
        offPanel()
        XCTAssertTrue(folder.waitForExistence(timeout: 5))
        XCTAssertTrue(tile(2).isHittable && control("settings").isHittable)
        XCTAssertEqual(tile(2).frame.midY, pinned.midY, accuracy: 2)
    }

    func testRenameAndReturn() {
        start()
        let original = tile(2).frame
        picture("Grid")
        folder.tap()
        let title = app.buttons["home.folder.title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let initial = tile(0).frame
        let titleY = title.frame.midY
        picture("Open")
        let input = app.textFields["home.folder.nameField"].firstMatch
        center(title).tap()
        XCTAssertFalse(input.waitForExistence(timeout: 0.6))
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        center(title).press(forDuration: 0.72)
        XCTAssertTrue(control("folder.clear").waitForExistence(timeout: 4))
        XCTAssertFalse(input.exists)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        picture("TitleEditWithoutKeyboard")
        center(title).tap()
        XCTAssertTrue(input.waitForExistence(timeout: 4))
        XCTAssertEqual(input.frame.midY, titleY, accuracy: 3)
        input.typeText(" Pro")
        picture("Keyboard")
        XCTAssertEqual(tile(0).frame.minY, initial.minY, accuracy: 2)
        input.typeText("\n")
        XCTAssertTrue(title.waitForExistence(timeout: 4))
        XCTAssertTrue(title.label.contains("Pro"))
        XCTAssertEqual(title.frame.midY, titleY, accuracy: 3)
        XCTAssertEqual(tile(0).frame.minY, initial.minY, accuracy: 2)
        offPanel()
        XCTAssertTrue(folder.waitForExistence(timeout: 4))
        XCTAssertEqual(tile(2).frame.minX, original.minX, accuracy: 2)
        XCTAssertEqual(tile(2).frame.minY, original.minY, accuracy: 2)
        picture("Returned")
    }

    func testMoveWholeFolder() {
        start()
        let position = tile(3).frame
        center(folder).press(forDuration: 0.65, thenDragTo: center(tile(3)), withVelocity: .slow, thenHoldForDuration: 0.35)
        picture("Moved")
        XCTAssertEqual(folder.frame.midX, position.midX, accuracy: 2)
        app.terminate()
        start(["-restore"])
        XCTAssertEqual(folder.frame.midX, position.midX, accuracy: 2)
    }

    func testTitleClearWhileEditing() {
        start(["-one"])
        folder.tap()
        let title = control("folder.title")
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let previous = title.label
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.54)).press(forDuration: 0.78)
        XCTAssertTrue(control("folder.clear").waitForExistence(timeout: 4))
        XCTAssertFalse(control("folder.nameField").exists)
        center(title).tap()
        let input = control("folder.nameField")
        XCTAssertTrue(input.waitForExistence(timeout: 4))
        center(control("folder.clear")).tap()
        XCTAssertEqual(input.value as? String ?? "", "")
        input.typeText("\n")
        XCTAssertTrue(title.waitForExistence(timeout: 4))
        XCTAssertEqual(title.label, previous)
        offPanel()
        XCTAssertTrue(folder.waitForExistence(timeout: 4))
    }

    func testWindowZoom() {
        start(["-one", "-windowZoom"])
        let rect = tile(2).frame
        for _ in 0..<2 {
            center(tile(2)).tap()
            let host = control("zoomHost")
            XCTAssertTrue(host.waitForExistence(timeout: 5))
            XCTAssertEqual(host.frame.midX, app.frame.midX, accuracy: 2)
            center(host).tap()
            let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: host)
            wait(for: [gone], timeout: 4)
            XCTAssertEqual(rect.midX, tile(2).frame.midX, accuracy: 2)
            XCTAssertTrue(tile(2).isHittable)
        }
    }

    func testPullToSearch() {
        start(["-one", "-ranked"])
        let oldFrame = tile(2).frame
        let startPoint = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.38))
        startPoint.press(forDuration: 0.04, thenDragTo: startPoint.withOffset(CGVector(dx: -3, dy: 122)))
        let field = control("searchField")
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertTrue(control("quick.install").waitForExistence(timeout: 4))
        XCTAssertFalse(control("expandSearch").exists)
        let suggestions = control("expandSuggestions")
        XCTAssertTrue(suggestions.waitForExistence(timeout: 4))
        XCTAssertTrue(tile(2).exists && tile(7).exists && tile(0).exists && tile(1).exists)
        XCTAssertFalse(tile(3).exists)
        let first = tile(2).frame
        let quick = control("quick.install").frame
        suggestions.tap()
        XCTAssertTrue(tile(3).waitForExistence(timeout: 3))
        XCTAssertGreaterThan(control("quick.install").frame.minY, quick.minY + 60)
        XCTAssertEqual(first.midY, tile(2).frame.midY, accuracy: 2)
        for i in 0...7 { XCTAssertTrue(tile(i).exists) }
        XCTAssertFalse(tile(8).exists)
        XCTAssertLessThan(tile(2).frame.midX, tile(7).frame.midX)
        XCTAssertEqual(tile(2).frame.midY, tile(1).frame.midY, accuracy: 2)
        XCTAssertEqual(tile(2).frame.midX, tile(3).frame.midX, accuracy: 2)
        XCTAssertGreaterThan(tile(3).frame.midY, tile(2).frame.midY)
        XCTAssertGreaterThan(field.frame.width, app.frame.width * 0.60)
        picture("Suggested")
        suggestions.tap()
        XCTAssertTrue(tile(3).waitForNonExistence(timeout: 3))
        XCTAssertEqual(quick.minY, control("quick.install").frame.minY, accuracy: 2)
        XCTAssertTrue(tile(2).isHittable)
        XCTAssertLessThan(tile(2).frame.midX, app.frame.width / 3)
        field.typeText("nothinghere")
        XCTAssertTrue(control("clearSearch").waitForExistence(timeout: 4))
        XCTAssertFalse(tile(2).exists)
        XCTAssertFalse(folder.exists)
        XCTAssertFalse(control("search").exists)
        XCTAssertTrue(control("destination.store").waitForExistence(timeout: 4))
        XCTAssertTrue(control("destination.maps").exists)
        let empty = app.coordinate(withNormalizedOffset: .zero).withOffset(
            CGVector(dx: field.frame.midX, dy: field.frame.minY - 38))
        empty.tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 4))
        XCTAssertTrue(control("search").waitForExistence(timeout: 4))
        control("search").tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("a")
        XCTAssertTrue(control("expandSearch").waitForExistence(timeout: 4))
        control("expandSearch").tap()
        XCTAssertTrue(tile(8).waitForExistence(timeout: 4))
        control("clearSearch").tap()
        XCTAssertTrue(control("quick.install").waitForExistence(timeout: 4))
        XCTAssertFalse(control("expandSearch").exists)
        field.typeText("Garden")
        XCTAssertTrue(tile(2).waitForExistence(timeout: 4))
        XCTAssertTrue(control("completeSearch").waitForExistence(timeout: 4))
        control("cancelSearch").tap()
        XCTAssertTrue(folder.waitForExistence(timeout: 4))
        XCTAssertEqual(oldFrame.midY, tile(2).frame.midY, accuracy: 2)
        XCTAssertEqual(oldFrame.midX, tile(2).frame.midX, accuracy: 2)
    }

    private func openWidgetGallery() {
        let blank = app.coordinate(withNormalizedOffset: CGVector(dx: 0.52, dy: 0.59))
        blank.press(forDuration: 0.8)
        checkMenuAtCenter(control("edit"), action: "Add Widget")
        XCTAssertTrue(control("widgetSearch").waitForExistence(timeout: 6))
    }

    private func expectClockPreview(_ name: String, page: Int) {
        let preview = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@", "home.widgetPreview", name)).firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 6))
        XCTAssertEqual(control("widgetPage").label, "\(page) / 10")
        XCTAssertEqual(preview.frame.midX, app.frame.midX, accuracy: 3)
    }

    func testWidgetDigitalSelection() {
        start(["-one"])
        openWidgetGallery()
        center(control("provider.clock")).tap()
        let add = control("addWidget")
        XCTAssertTrue(add.waitForExistence(timeout: 6))
        expectClockPreview("Clock Digital", page: 1)
        center(add).tap()
        XCTAssertTrue(control("widget.digital").waitForExistence(timeout: 6))
        XCTAssertFalse(control("widget.clock").exists)
        picture("HomeDigital")
    }

    func testWidgetStackAndRestore() {
        start(["-pair"])
        let clock = control("widget.clock")
        let month = control("widget.calendar")
        let target = center(month)
        let destination = month.frame.midX
        center(clock).press(forDuration: 0.55, thenDragTo: target, withVelocity: .slow, thenHoldForDuration: 0.54)
        XCTAssertTrue(control("done").waitForExistence(timeout: 5))
        center(control("done")).tap()
        XCTAssertTrue(month.waitForNonExistence(timeout: 5))
        XCTAssertEqual(clock.frame.midX, destination, accuracy: 3)
        picture("WidgetStack")
        clock.swipeUp()
        XCTAssertTrue(month.waitForExistence(timeout: 5))
        XCTAssertFalse(control("searchField").exists)
        app.terminate()
        start(["-pair", "-restore"])
        XCTAssertTrue(month.waitForExistence(timeout: 5))
        XCTAssertFalse(clock.exists)
        month.swipeDown()
        XCTAssertTrue(clock.waitForExistence(timeout: 5))
        XCTAssertFalse(control("searchField").exists)
    }

    func testWidgetPairDragAndRestore() {
        start(["-pair"])
        let clock = control("widget.clock")
        let month = control("widget.calendar")
        XCTAssertTrue(clock.waitForExistence(timeout: 5))
        XCTAssertTrue(month.waitForExistence(timeout: 5))
        let left = clock.frame, right = month.frame
        XCTAssertEqual(left.minY, right.minY, accuracy: 2)
        XCTAssertLessThan(left.maxX, right.minX)
        XCTAssertEqual(left.minX, app.frame.width - right.maxX, accuracy: 3)
        picture("TwoWidgets")
        let grip = center(clock)
        grip.press(forDuration: 0.55, thenDragTo: grip.withOffset(CGVector(dx: right.midX - left.midX, dy: 202)),
                   withVelocity: .slow, thenHoldForDuration: 0.34)
        XCTAssertTrue(control("done").waitForExistence(timeout: 5))
        center(control("done")).tap()
        XCTAssertTrue(control("done").waitForNonExistence(timeout: 5))
        let moved = clock.frame
        XCTAssertEqual(moved.midX, right.midX, accuracy: 3)
        XCTAssertGreaterThan(moved.minY, right.maxY)
        XCTAssertEqual(month.frame.minY, right.minY, accuracy: 2)
        XCTAssertFalse(moved.intersects(folder.frame))
        picture("MovedClock")
        app.terminate()
        start(["-pair", "-restore"])
        XCTAssertTrue(clock.waitForExistence(timeout: 6))
        XCTAssertEqual(clock.frame.midY, moved.midY, accuracy: 2)
        XCTAssertEqual(clock.frame.midX, moved.midX, accuracy: 2)
    }

    func testWidgetGalleryAndRestore() {
        start(["-one"])
        let initial = folder.frame
        openWidgetGallery()
        let field = control("widgetSearch")
        picture("WidgetGallery")
        field.tap()
        field.typeText("clo")
        let clock = control("provider.clock")
        XCTAssertTrue(clock.waitForExistence(timeout: 5))
        XCTAssertFalse(control("provider.calendar").exists)
        center(clock).tap()
        let add = control("addWidget")
        XCTAssertTrue(add.waitForExistence(timeout: 6))
        expectClockPreview("Clock Digital", page: 1)
        picture("WidgetCarousel")
        // Move from Digital to Clock I with an actual horizontal gesture.
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.79, dy: 0.54))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.22, dy: 0.54))
        from.press(forDuration: 0.04, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.1)
        expectClockPreview("Clock I", page: 2)
        picture("WidgetAnalog")
        center(add).tap()
        let widget = control("widget.clock")
        XCTAssertTrue(widget.waitForExistence(timeout: 6))
        XCTAssertTrue(control("done").waitForExistence(timeout: 5))
        center(control("done")).tap()
        XCTAssertTrue(control("done").waitForNonExistence(timeout: 4))
        XCTAssertTrue(widget.isHittable)
        let frame = widget.frame
        XCTAssertGreaterThan(frame.width, initial.width * 2)
        XCTAssertFalse(frame.intersects(folder.frame))
        XCTAssertGreaterThan(folder.frame.minX, frame.maxX)
        picture("HomeClock")
        app.terminate()
        start(["-one", "-restore"])
        XCTAssertTrue(widget.waitForExistence(timeout: 6))
        XCTAssertEqual(widget.frame.midX, frame.midX, accuracy: 2)
        XCTAssertEqual(widget.frame.midY, frame.midY, accuracy: 2)
        XCTAssertFalse(widget.frame.intersects(folder.frame))
        center(widget).tap()
        XCTAssertTrue(add.waitForExistence(timeout: 6))
        expectClockPreview("Clock I", page: 2)
        picture("WidgetReopened")
    }

    func testGroupApps() {
        start()
        let destination = tile(2).frame
        center(tile(2)).press(forDuration: 0.65, thenDragTo: center(tile(3)), withVelocity: .slow, thenHoldForDuration: 0.35)
        // The title and accessibility button can exist with an empty face.
        // Check the white book and leaf in the two miniature cells, both
        // at handoff and once the separate landing views have disappeared.
        func checkArtwork(_ name: String) {
            let shot = XCUIScreen.main.screenshot()
            picture(name, from: shot)
            guard let pixels = rendered([destination], from: shot).first, pixels.count == 4096 else {
                XCTFail("Missing folder screenshot")
                return
            }
            for x in [6, 24] {
                var bright = 0
                for row in 4..<60 {
                    for column in x..<(x + 16) where pixels[row * 64 + column] > 213 { bright += 1 }
                }
                XCTAssertGreaterThan(bright, 2, "Missing thumbnail at x=\(x) in \(name)")
            }
        }
        checkArtwork("Grouped")
        XCTAssertEqual(app.buttons.matching(identifier: "home.folder").count, 2)
        checkArtwork("GroupedAtRest")
    }

    func testAddToFolder() {
        start(["-one", "-glass"])
        let first = folder.frame
        center(tile(2)).press(forDuration: 0.65, thenDragTo: center(folder), withVelocity: .slow, thenHoldForDuration: 0.4)
        XCTAssertTrue(control("done").waitForExistence(timeout: 5))
        XCTAssertTrue(tile(2).waitForNonExistence(timeout: 4))
        center(control("done")).tap()
        XCTAssertEqual(folder.frame.midX, first.midX, accuracy: 2)
        folder.tap()
        XCTAssertTrue(tile(2).waitForExistence(timeout: 5))
        XCTAssertLessThan(tile(1).frame.midX, tile(2).frame.midX)
        picture("AddedToExistingFolder")
        offPanel()
        XCTAssertTrue(folder.waitForExistence(timeout: 5))
        XCTAssertTrue(tile(2).waitForNonExistence(timeout: 4))
        app.terminate()
        start(["-one", "-restore"])
        folder.tap()
        XCTAssertTrue(tile(2).waitForExistence(timeout: 5))
    }

    func testFastFolderDrop() {
        start(["-one", "-glass"])
        let target = tile(2).frame
        center(tile(3)).press(forDuration: 0.60, thenDragTo: center(tile(2)), withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(control("done").waitForExistence(timeout: 5))
        XCTAssertTrue(tile(3).waitForNonExistence(timeout: 4))
        center(control("done")).tap()
        let created = app.buttons.matching(identifier: "home.folder").element(boundBy: 1)
        XCTAssertTrue(created.waitForExistence(timeout: 5))
        XCTAssertEqual(created.frame.midX, target.midX, accuracy: 2)
        created.tap()
        XCTAssertTrue(tile(2).waitForExistence(timeout: 5))
        XCTAssertTrue(tile(3).exists)
        XCTAssertLessThan(tile(2).frame.midX, tile(3).frame.midX)
        offPanel()
        XCTAssertTrue(created.waitForExistence(timeout: 5))
    }

    func testEmptySpaceEditing() {
        start(["-one", "-glass"])
        let blank = app.coordinate(withNormalizedOffset: CGVector(dx: 0.53, dy: 0.59))
        let done = control("done")
        let badge = control("minus.local/sample2")
        let origin = tile(2).frame
        let boxes = [origin, tile(3).frame, control("settings").frame]
        let rest = rendered(boxes)
        XCTAssertFalse(badge.exists)
        blank.press(forDuration: 0.8)
        XCTAssertTrue(done.waitForExistence(timeout: 4))
        XCTAssertTrue(badge.waitForExistence(timeout: 4))
        XCTAssertFalse(control("minus.folder/test").exists)
        XCTAssertEqual(tile(2).frame.midY, origin.midY, accuracy: 2)
        picture("Editing")
        center(done).tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 4))
        XCTAssertFalse(badge.exists)
        assertAtRest(boxes, baseline: rest)
        blank.press(forDuration: 0.8)
        XCTAssertTrue(done.waitForExistence(timeout: 4))
        blank.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 4))
        XCTAssertEqual(tile(2).frame.midX, origin.midX, accuracy: 2)
        assertAtRest(boxes, baseline: rest)
    }

    func testLiveVacancy() {
        start(["-one", "-probe", "-reflow"])
        let old = tile(2).frame
        let end = tile(4).frame
        let after = center(tile(4)).withOffset(CGVector(dx: end.width * 0.46, dy: 0))
        center(tile(2)).press(forDuration: 0.65, thenDragTo: after, withVelocity: .slow, thenHoldForDuration: 0.4)
        XCTAssertTrue(control("done").waitForExistence(timeout: 4))
        let value = app.descendants(matching: .any)["motion.probe"].firstMatch.value as? String
        XCTAssertGreaterThanOrEqual(Int(value ?? "") ?? 0, 2)
        XCTAssertEqual(tile(3).frame.midX, old.midX, accuracy: 2)
        XCTAssertEqual(tile(2).frame.midX, end.midX, accuracy: 2)
        center(control("done")).tap()
        XCTAssertTrue(control("done").waitForNonExistence(timeout: 4))
        assertAtRest([tile(2).frame, tile(3).frame, control("settings").frame])
        app.terminate()
        start(["-restore", "-one"])
        XCTAssertEqual(tile(3).frame.midX, old.midX, accuracy: 2)
        XCTAssertEqual(tile(2).frame.midX, end.midX, accuracy: 2)
    }

    func testEditInsideFolder() {
        start(["-one"])
        XCTAssertTrue(tile(2).isHittable)
        folder.tap()
        XCTAssertTrue(tile(0).waitForExistence(timeout: 5))
        XCTAssertFalse(tile(2).exists)
        let blank = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
        blank.press(forDuration: 0.8)
        let badge = control("minus.local/sample1")
        XCTAssertTrue(badge.waitForExistence(timeout: 4))
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        picture("FolderEditing")
        center(badge).tap()
        XCTAssertTrue(tile(1).waitForNonExistence(timeout: 4))
        XCTAssertTrue(tile(0).isHittable)
        offPanel()
        XCTAssertTrue(control("done").waitForExistence(timeout: 5))
        XCTAssertTrue(folder.exists && tile(1).isHittable)
        XCTAssertTrue(tile(2).isHittable)
        folder.tap()
        XCTAssertTrue(control("minus.local/sample0").waitForExistence(timeout: 4))
        center(control("minus.local/sample0")).tap()
        XCTAssertTrue(control("done").waitForExistence(timeout: 5))
        XCTAssertFalse(folder.exists)
        XCTAssertTrue(tile(1).isHittable && tile(0).isHittable)
    }

    func testDockMinusOnlyUnpins() {
        start(["-one", "-pinned"])
        let dockY = tile(2).frame.midY
        let blank = app.coordinate(withNormalizedOffset: CGVector(dx: 0.56, dy: 0.58))
        blank.press(forDuration: 0.8)
        center(control("minus.local/sample2")).tap()
        XCTAssertTrue(control("done").waitForExistence(timeout: 4))
        center(control("done")).tap()
        XCTAssertLessThan(tile(2).frame.midY, dockY - 60)
        XCTAssertEqual(folder.frame.midY, dockY, accuracy: 2)
        XCTAssertTrue(tile(2).isHittable)
    }

    func testFolderMemberOrder() {
        start(["-one"])
        let position = folder.frame
        folder.tap()
        XCTAssertTrue(tile(0).waitForExistence(timeout: 5))
        let first = tile(0).frame
        center(tile(0)).press(forDuration: 0.65, thenDragTo: center(tile(1)), withVelocity: .slow, thenHoldForDuration: 0.4)
        XCTAssertTrue(control("minus.local/sample0").waitForExistence(timeout: 5))
        XCTAssertEqual(tile(1).frame.midX, first.midX, accuracy: 2)
        offPanel()
        center(control("done")).tap()
        XCTAssertEqual(folder.frame.midX, position.midX, accuracy: 2)
        folder.tap()
        XCTAssertTrue(tile(1).waitForExistence(timeout: 5))
        XCTAssertEqual(tile(1).frame.midX, first.midX, accuracy: 2)
    }

    func testPullOutAndPlace() {
        start(["-one", "-glass"])
        let last = tile(4).frame
        let destination = center(tile(4)).withOffset(CGVector(dx: last.width * 0.45, dy: 0))
        folder.tap()
        XCTAssertTrue(tile(0).waitForExistence(timeout: 5))
        center(tile(0)).press(forDuration: 0.65, thenDragTo: destination, withVelocity: .slow, thenHoldForDuration: 0.65)
        XCTAssertTrue(control("done").waitForExistence(timeout: 5))
        XCTAssertTrue(folder.exists && tile(0).isHittable)
        XCTAssertFalse(tile(1).exists)
        XCTAssertGreaterThan(tile(0).frame.midY, tile(4).frame.midY)
        picture("Extracted")
        center(control("done")).tap()
        app.terminate()
        start(["-one", "-restore"])
        XCTAssertTrue(tile(0).isHittable)
        XCTAssertFalse(tile(1).exists)
        folder.tap()
        XCTAssertTrue(tile(1).waitForExistence(timeout: 5))
        XCTAssertFalse(tile(0).exists)
    }

    func testOffsetGripIntoFolder() {
        start(["-one", "-glass"])
        // The finger finishes over the insertion boundary. The artwork
        // itself overlaps the target, as when gripping the top-right.
        let w = tile(2).frame.width
        let start = center(tile(2)).withOffset(CGVector(dx: w * 0.34, dy: -w * 0.19))
        let end = center(folder).withOffset(CGVector(dx: w * 0.49, dy: -w * 0.19))
        start.press(forDuration: 0.58, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0.25)
        XCTAssertTrue(control("done").waitForExistence(timeout: 5))
        XCTAssertTrue(tile(2).waitForNonExistence(timeout: 4))
        center(control("done")).tap()
        folder.tap()
        XCTAssertTrue(tile(2).waitForExistence(timeout: 5))
    }

    func testHeldMenuIntoDrag() {
        start(["-one"])
        center(tile(2)).press(forDuration: 1.15, thenDragTo: center(tile(3)),
                              withVelocity: .slow, thenHoldForDuration: 0.36)
        XCTAssertTrue(control("done").waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "home.folder").count, 2)
        XCTAssertTrue(tile(2).waitForNonExistence(timeout: 4))
    }

    func testStationaryMenu() {
        start()
        // Release after the hold preview. The shorter stationary path
        // is exercised by editLook() and must expose the same actions.
        center(tile(2)).press(forDuration: 1.15)
        picture("Menu")
        let command = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Containers")).firstMatch
        XCTAssertTrue(command.waitForExistence(timeout: 5))
        XCTAssertTrue(command.isHittable)
        XCTAssertFalse(control("done").exists)
    }

    func testFolderPages() {
        start(["-many"])
        folder.tap()
        XCTAssertTrue(tile(0).waitForExistence(timeout: 4))
        picture("Nine")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.78, dy: 0.50))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.50)))
        picture("Page2")
        XCTAssertTrue(tile(9).isHittable)
    }
}
