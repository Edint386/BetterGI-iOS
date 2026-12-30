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
}
