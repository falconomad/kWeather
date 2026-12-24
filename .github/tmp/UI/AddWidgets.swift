import XCTest
final class AddWidgets: XCTestCase {
    let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    func tap(_ names: [String], _ wait: Double = 6) -> Bool {
        let end = Date.now + wait
        while Date.now < end {
            for n in names { for q in [board.buttons, board.staticTexts, board.cells, board.collectionViews.cells] {
                let e = q.matching(NSPredicate(format: "label == %@ OR identifier == %@", n, n)).firstMatch
                if e.exists && e.isHittable { e.tap(); return true } } }
            usleep(300_000)
        }
        print("MISSING \(names)\n" + board.debugDescription); return false
    }
    func add(swipes: Int) {
        XCUIDevice.shared.press(.home); sleep(1)
        board.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(forDuration: 2.5)
        _ = tap(["Edit"]); _ = tap(["Add Widget"]); sleep(2)
        let field = board.searchFields.firstMatch
        if field.waitForExistence(timeout: 5) { field.tap(); field.typeText("Look") }
        sleep(2)
        if !tap(["Look"]) { return }
        sleep(2)
        for _ in 0..<swipes { board.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.55)).press(forDuration: 0.05, thenDragTo: board.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.55))); sleep(1) }
        let add = board.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).firstMatch
        if add.waitForExistence(timeout: 4) { add.tap() } else { print("NO ADD\n" + board.debugDescription) }
        sleep(2)
        print("SHOWN \(swipes)"); _ = tap(["Done"], 3); XCUIDevice.shared.press(.home); sleep(1)
    }
    let look = XCUIApplication()
    func shot(_ name: String) {
        let u = URL(fileURLWithPath: NSTemporaryDirectory() + name + ".png")
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: u)
        print("SHOT", name, u.path, "app in front:", look.state == .runningForeground, Date.now.timeIntervalSince1970)
    }
    func testAdd() {
        XCUIApplication().launch(); sleep(1)
        add(swipes: 2); shot("a1"); add(swipes: 0); shot("a2")
        if look.state == .runningForeground { XCUIDevice.shared.press(.home); sleep(2) }
        shot("a3")
        print("READY"); sleep(8)
        for e in board.buttons.allElementsBoundByIndex where e.exists { print("BUTTON", e.label, e.frame) }
        let who = board.buttons.matching(NSPredicate(format: "label IN %@", ["Rain", "Rain cloud", "Raining"]))
        print("CHARACTERS", who.count)
        for i in 0..<4 {
            let n = max(who.count, 1), e = who.element(boundBy: i % n)
            if e.exists { print("TAP", i, e.frame, Date.now.timeIntervalSince1970); e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap() }
            sleep(1); shot("t\(i)"); sleep(5)
        }
        print("DONE"); sleep(5)
    }
}

