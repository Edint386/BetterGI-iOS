import XCTest

final class TouchUITests: XCTestCase {
    @MainActor
    private func evidence(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testPreviewOnly() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        let duo = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4"
        XCTAssertTrue(app.buttons["startTouch"].waitForExistence(timeout: 15))
        XCTAssertEqual(app.buttons["startTouch"].isEnabled, duo)
        evidence("助手首页")
        app.buttons["标定"].tap()
        XCTAssertTrue(app.buttons["loadSample"].waitForExistence(timeout: 5))
        app.buttons["loadSample"].tap()
        XCTAssertTrue(app.staticTexts["suggestedAction"].waitForExistence(timeout: 75))
        XCTAssertTrue(app.staticTexts["suggestedAction"].label.contains("薄荷"))
        evidence("拾取演练")
        app.buttons["剧情"].tap()
        let label = app.staticTexts["suggestedAction"]
        let expected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "推进剧情"), object: label)
        XCTAssertEqual(XCTWaiter.wait(for: [expected], timeout: 45), .completed)
        evidence("剧情演练")
        app.buttons["选项"].tap()
        let note = app.staticTexts["analysisNote"]
        let manual = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "手动选择"), object: note)
        XCTAssertEqual(XCTWaiter.wait(for: [manual], timeout: 45), .completed)
        evidence("分支暂停")
        app.buttons["助手"].tap()
        XCTAssertEqual(app.buttons["startTouch"].isEnabled, duo)
    }

    @MainActor
    private func setSwitch(_ control: XCUIElement, _ enabled: Bool) {
        XCTAssertTrue(control.waitForExistence(timeout: 10))
        let value = enabled ? "1" : "0"
        guard control.value as? String != value else { return }
        let native = control.switches.firstMatch
        let target = native.exists ? native : control
        XCTAssertTrue(target.isHittable)
        // 显式按住一小段时间，在繁忙的模拟器上仍然产生完整的按下和抬起。
        let offset = target.frame.width > 100 ? 0.86 : 0.5
        print("Toggle", control.label, control.frame, target.frame, "->", value)
        target.coordinate(withNormalizedOffset: CGVector(dx: offset, dy: 0.5)).press(forDuration: 0.14)
        let predicate = NSPredicate(format: "value == %@", value)
        let change = XCTNSPredicateExpectation(predicate: predicate, object: control)
        let actual = XCTWaiter.wait(for: [change], timeout: 10)
        if actual != .completed { evidence("开关未变化" + control.label) }
        XCTAssertEqual(actual, .completed)
    }

    @MainActor
    func testBasicControlsAndPersistence() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        let tools = app.buttons["basicSettings"]
        XCTAssertTrue(tools.waitForExistence(timeout: 20))
        tools.tap()
        let quick = app.switches["快速传送"].firstMatch
        XCTAssertTrue(quick.waitForExistence(timeout: 8))
        setSwitch(quick, true)
        evidence("常用功能")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["startTouch"].waitForExistence(timeout: 18))
        XCTAssertTrue(app.buttons["startTouch"].isEnabled)
        tools.tap()
        XCTAssertTrue(quick.waitForExistence(timeout: 8))
        XCTAssertEqual(quick.value as? String, "1")
        setSwitch(quick, false)
        let expedition = app.switches["领取探索派遣"].firstMatch
        app.swipeUp()
        XCTAssertTrue(expedition.waitForExistence(timeout: 5))
        let resend = app.switches["redispatchToggle"].firstMatch
        let close = app.switches["dismissToggle"].firstMatch
        XCTAssertTrue(resend.waitForExistence(timeout: 5))
        XCTAssertFalse(resend.isEnabled)
        setSwitch(expedition, true)
        XCTAssertTrue(resend.isEnabled)
        XCTAssertTrue(close.isEnabled)
        evidence("再派遣开关")
        setSwitch(expedition, false)
        XCTAssertFalse(resend.isEnabled)
        XCTAssertFalse(close.isEnabled)
    }
}
