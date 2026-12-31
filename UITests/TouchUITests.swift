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
    func testFirstLaunchAndBackgroundPreferences() {
        continueAfterFailure = false
        let app = XCUIApplication()
        let language = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launchArguments = language + ["-deviceGuideSeen", "NO"]
        app.launch()
        let next = app.buttons["setupNext"]
        XCTAssertTrue(next.waitForExistence(timeout: 25))
        XCTAssertTrue(app.staticTexts["setupTitle"].label.contains("iPhone"))
        evidence("01-开发者模式")
        next.tap()
        XCTAssertTrue(app.buttons["verifyAutomation"].waitForExistence(timeout: 10))
        evidence("02-自动化")
        app.buttons["先设置后台"].tap()
        let audio = app.buttons["mode.mixedAudio"]
        XCTAssertTrue(audio.waitForExistence(timeout: 8))
        audio.tap()
        XCTAssertTrue(app.buttons["testAudio"].waitForExistence(timeout: 8))
        evidence("03-后台设置")
        app.buttons["testAudio"].tap()
        let status = app.staticTexts["audioResult"]
        XCTAssertTrue(status.waitForExistence(timeout: 12))
        XCTAssertTrue(status.label.contains("测试已停止"))
        XCTAssertFalse(app.buttons["askLocation"].exists)
        let backup = app.switches["locationBackup"].firstMatch
        app.swipeUp()
        setSwitch(backup, true)
        XCTAssertTrue(app.buttons["askLocation"].waitForExistence(timeout: 8))
        evidence("04-定位可选")
        setSwitch(backup, false)
        XCTAssertFalse(app.buttons["askLocation"].exists)
        next.tap()
        XCTAssertTrue(app.buttons["startTouch"].waitForExistence(timeout: 15))
        app.terminate()
        app.launchArguments = language
        app.launch()
        XCTAssertTrue(app.buttons["startTouch"].waitForExistence(timeout: 20))
        XCTAssertFalse(next.exists)
        app.buttons["设置"].tap()
        XCTAssertTrue(app.buttons["deviceSetup"].waitForExistence(timeout: 8))
        app.buttons["deviceSetup"].tap()
        XCTAssertTrue(app.buttons["setupStep2"].waitForExistence(timeout: 8))
        app.buttons["setupStep2"].tap()
        XCTAssertTrue(audio.waitForExistence(timeout: 8))
        XCTAssertTrue(audio.isSelected)
        app.buttons["mode.system"].tap()
        XCTAssertFalse(app.buttons["testAudio"].exists)
        app.buttons["dismissSetup"].tap()
    }

    @MainActor
    func testPreparedSimulatorGuidance() throws {
        #if targetEnvironment(simulator)
        guard let sdk = ProcessInfo.processInfo.environment["DEVICE_FRAMEWORK_DIR"] else {
            throw XCTSkip("需要通过 TEST_RUNNER_DEVICE_FRAMEWORK_DIR 指定模拟器开发者框架。")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-deviceGuideSeen", "NO"]
        app.launchEnvironment["POKI_SIMULATOR_DEVELOPER_DIR"] = sdk
        app.launch()
        let next = app.buttons["setupNext"]
        let indicator = app.staticTexts["verificationStatus"]
        func shows(_ word: String, within seconds: Double) -> Bool {
            let predicate = NSPredicate(format: "label CONTAINS %@", word)
            let event = XCTNSPredicateExpectation(predicate: predicate, object: indicator)
            return XCTWaiter.wait(for: [event], timeout: seconds) == .completed
        }
        XCTAssertTrue(next.waitForExistence(timeout: 20))
        XCTAssertTrue(shows("框架可用", within: 35))
        evidence("05-框架可用")
        next.tap()
        // XCUITest 本身占用系统自动化连接。真实验证由独立的 SetupIntegration 运行。
        XCTAssertTrue(app.buttons["verifyAutomation"].waitForExistence(timeout: 8))
        XCTAssertTrue(shows("尚未验证", within: 8))
        evidence("06-准备验证")
        app.buttons["dismissSetup"].tap()
        XCTAssertTrue(app.buttons["startTouch"].waitForExistence(timeout: 12))
        #endif
    }

    @MainActor
    func testPhoneRecoveryWithoutAConnection() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-deviceGuideSeen", "NO"]
        app.launch()
        let setup = app.buttons["setupRecovery"]
        XCTAssertTrue(setup.waitForExistence(timeout: 30))
        setup.tap()
        XCTAssertTrue(app.navigationBars["手机恢复"].waitForExistence(timeout: 15))
        let pair = app.buttons["beginLocalPairing"]
        XCTAssertTrue(pair.waitForExistence(timeout: 10))
        XCTAssertFalse(pair.isEnabled, "No network pairing on Simulator")
        XCTAssertFalse(app.buttons["restoreAutomation"].exists)
        if ProcessInfo.processInfo.environment["REQUIRE_RECOVERY_IMAGE"] == "1" {
            let ok = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", "已校验", "已校验"))
            XCTAssertTrue(ok.firstMatch.waitForExistence(timeout: 20))
        }
        evidence("07-手机恢复")
        let rocket = app.buttons["Shadowrocket"]
        if !rocket.isHittable { app.swipeUp() }
        XCTAssertTrue(rocket.waitForExistence(timeout: 8))
        rocket.tap()
        let route = app.staticTexts["loopbackRoute"]
        XCTAssertTrue(route.waitForExistence(timeout: 5))
        XCTAssertEqual(route.label, "10.7.0.1/32")
        XCTAssertFalse(app.buttons["testLocalConnection"].isEnabled)
        evidence("08-回环设置")
        app.buttons["recoveryDone"].tap()
        app.buttons["dismissSetup"].tap()
        XCTAssertTrue(app.buttons["startTouch"].waitForExistence(timeout: 12))
        app.buttons["设置"].tap()
        XCTAssertTrue(app.buttons["openRecovery"].waitForExistence(timeout: 8))
        app.buttons["openRecovery"].tap()
        XCTAssertTrue(app.buttons["recoveryDone"].waitForExistence(timeout: 10))
        app.buttons["recoveryDone"].tap()
    }

    @MainActor
    func testPreparedPhoneOffersDirectVerificationBeforePairing() throws {
        guard let sdk = ProcessInfo.processInfo.environment["DEVICE_FRAMEWORK_DIR"] else {
            throw XCTSkip("需要通过 TEST_RUNNER_DEVICE_FRAMEWORK_DIR 指定模拟器开发者框架。")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-deviceGuideSeen", "NO"]
        app.launchEnvironment["POKI_SIMULATOR_DEVELOPER_DIR"] = sdk
        app.launch()
        let available = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "框架可用"),
                                                   object: app.staticTexts["verificationStatus"])
        XCTAssertEqual(XCTWaiter.wait(for: [available], timeout: 40), .completed)
        app.buttons["setupRecovery"].tap()
        XCTAssertTrue(app.buttons["directVerification"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["restoreAutomation"].exists)
        XCTAssertFalse(app.buttons["beginLocalPairing"].isEnabled)
        evidence("09-无需回环")
        app.buttons["recoveryDone"].tap()
    }

    @MainActor
    func testPreviewOnly() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-deviceGuideSeen", "YES"]
        app.launch()
        let duo = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4"
        XCTAssertTrue(app.navigationBars["BetterGI for iOS"].waitForExistence(timeout: 20))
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
    func testBrandAndCatalog() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-deviceGuideSeen", "YES"]
        app.launch()
        XCTAssertTrue(app.navigationBars["BetterGI for iOS"].waitForExistence(timeout: 20))
        app.buttons["设置"].tap()
        let duration = app.descendants(matching: .any)["runDuration"].firstMatch
        XCTAssertTrue(duration.waitForExistence(timeout: 10))
        XCTAssertTrue(duration.label.contains("直到手动停止") || (duration.value as? String) == "直到手动停止")
        evidence("持续运行")
        let pickup = app.buttons["pickupSettings"]
        XCTAssertTrue(pickup.waitForExistence(timeout: 6))
        pickup.tap()
        XCTAssertTrue(app.switches["useBetterGIDrops"].waitForExistence(timeout: 8))
        evidence("拾取名单")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["设置"].waitForExistence(timeout: 15))
        app.buttons["设置"].tap()
        app.swipeUp()
        let about = app.buttons["aboutApp"]
        XCTAssertTrue(about.waitForExistence(timeout: 6))
        about.tap()
        XCTAssertTrue(app.staticTexts["BetterGI for iOS"].waitForExistence(timeout: 6))
        evidence("关于")
        app.swipeUp()
        let license = app.descendants(matching: .any)["license.LICENSE"].firstMatch
        XCTAssertTrue(license.waitForExistence(timeout: 8))
        license.tap()
        let licenseText = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "GNU AFFERO GENERAL PUBLIC LICENSE"))
        XCTAssertTrue(licenseText.firstMatch.waitForExistence(timeout: 10))
        evidence("开源许可")
    }

    @MainActor
    private func setSwitch(_ control: XCUIElement, _ enabled: Bool) {
        XCTAssertTrue(control.waitForExistence(timeout: 10))
        let value = enabled ? "1" : "0"
        guard control.value as? String != value else { return }
        let native = control.switches.firstMatch
        let target = native.exists ? native : control
        XCTAssertTrue(target.isHittable)
        print("Toggle", control.label, control.frame, target.frame, "->", value)
        // Duo 的辅助功能树会同时暴露整行和 UISwitch；用开关本身的中心落点。
        let dx = target.frame.width > 100 ? 0.86 : 0.5
        target.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: 0.5)).press(forDuration: 0.10)
        let predicate = NSPredicate(format: "value == %@", value)
        let change = XCTNSPredicateExpectation(predicate: predicate, object: control)
        let actual = XCTWaiter.wait(for: [change], timeout: 10)
        if actual != .completed { evidence("开关未变化" + control.label) }
        XCTAssertEqual(actual, .completed)
    }

    @MainActor
    func testCloudPresetOnDuo() throws {
        guard ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4"
        else { throw XCTSkip("此场景只在 Duo 模拟器运行") }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-deviceGuideSeen", "YES"]
        app.launch()
        XCTAssertTrue(app.buttons["设置"].waitForExistence(timeout: 20))
        app.buttons["设置"].tap()
        let client = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "客户端")).firstMatch
        XCTAssertTrue(client.waitForExistence(timeout: 10))
        client.tap()
        let cloud = app.buttons["云·原神"]
        XCTAssertTrue(cloud.waitForExistence(timeout: 8))
        cloud.tap()
        let preset = app.switches["useCloudWorld"].firstMatch
        XCTAssertTrue(preset.waitForExistence(timeout: 8))
        XCTAssertEqual(preset.value as? String, "1")
        evidence("云游戏设置")
        app.buttons["助手"].tap()
        XCTAssertTrue(app.buttons["startTouch"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["startTouch"].isEnabled)
        XCTAssertFalse(app.buttons["待标记 · 大世界"].exists)
        evidence("云游戏首页")
    }

    @MainActor
    func testDailyControlsAndOptIn() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages","(zh-Hans)","-AppleLocale","zh_CN","-deviceGuideSeen","YES"]
        app.launch()
        let home = app.buttons["dailyHome"]
        XCTAssertTrue(home.waitForExistence(timeout:30))
        if !home.isHittable { app.swipeUp() }
        home.tap()
        let everyDay=app.switches["每日委托奖励"].firstMatch
        XCTAssertTrue(everyDay.waitForExistence(timeout:10))
        setSwitch(everyDay,true)
        let general=app.switches["extraRewards"].firstMatch
        setSwitch(general,true)
        evidence("060-日常入口")
        setSwitch(general,false)
        app.terminate()
        app.launch()
        XCTAssertTrue(home.waitForExistence(timeout:30))
        home.tap()
        XCTAssertTrue(everyDay.waitForExistence(timeout:10))
        XCTAssertEqual(everyDay.value as? String,"1")
        setSwitch(everyDay,false)
        let explore=app.buttons["provisions"]
        if !explore.isHittable { app.swipeUp() }
        XCTAssertTrue(explore.waitForExistence(timeout:8))
        explore.tap()
        let eat=app.switches["eat"].firstMatch
        XCTAssertTrue(eat.waitForExistence(timeout:10))
        XCTAssertFalse(eat.isEnabled)
        XCTAssertEqual(eat.value as? String,"0")
        let cooker=app.switches["cook"].firstMatch
        XCTAssertTrue(cooker.waitForExistence(timeout:10))
        setSwitch(cooker,true)
        evidence("060-食物与烹饪")
        setSwitch(cooker,false)
        let heal = app.switches["lowHealth"].firstMatch
        if !heal.isHittable { app.swipeUp() }
        XCTAssertTrue(heal.waitForExistence(timeout:8))
        XCTAssertFalse(heal.isEnabled)
        XCTAssertEqual(heal.value as? String, "0")
    }

    @MainActor
    func testDailyRouteAndLootModes() {
        continueAfterFailure = false
        let app=XCUIApplication()
        app.launchArguments=["-AppleLanguages","(zh-Hans)","-AppleLocale","zh_CN","-deviceGuideSeen","YES"]
        app.launch()
        let home=app.buttons["dailyHome"]
        XCTAssertTrue(home.waitForExistence(timeout:30))
        home.tap()
        let route=app.buttons["moreStory"]
        if !route.isHittable { app.swipeUp() }
        XCTAssertTrue(route.waitForExistence(timeout:8))
        route.tap()
        let hangout=app.switches["hangout"].firstMatch
        XCTAssertTrue(hangout.waitForExistence(timeout:10))
        setSwitch(hangout,true)
        evidence("060-邀约")
        setSwitch(hangout,false)
        app.terminate()
        app.launch()
        XCTAssertTrue(home.waitForExistence(timeout:30))
        home.tap()
        let loot=app.buttons["dailyLoot"]
        XCTAssertTrue(loot.waitForExistence(timeout:10))
        loot.tap()
        let allow=app.buttons["白名单"]
        XCTAssertTrue(allow.waitForExistence(timeout:10))
        allow.tap()
        let fuzzy=app.switches["fuzzyLoot"].firstMatch
        XCTAssertTrue(fuzzy.waitForExistence(timeout:8))
        setSwitch(fuzzy,true)
        setSwitch(fuzzy,false)
        app.buttons["黑名单"].tap()
        let personal=app.switches["personalOverrides"].firstMatch
        XCTAssertTrue(personal.waitForExistence(timeout:8))
        XCTAssertEqual(personal.value as? String,"0")
        evidence("060-黑名单")
        let quick=app.buttons["极速拾取"]
        XCTAssertTrue(quick.waitForExistence(timeout:8))
        quick.tap()
        XCTAssertTrue(quick.isSelected)
        evidence("060-拾取")
        allow.tap()
    }

    @MainActor
    func testStoryTimingAndOptIn() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages","(zh-Hans)","-AppleLocale","zh_CN","-deviceGuideSeen","YES"]
        app.launch()
        let settings = app.buttons["设置"]
        XCTAssertTrue(settings.waitForExistence(timeout:30))
        settings.tap()
        let link = app.buttons["storySettings"]
        XCTAssertTrue(link.waitForExistence(timeout:12))
        if !link.isHittable { app.swipeUp() }
        link.tap()
        let advance = app.switches["advanceDialogue"].firstMatch
        let choose = app.switches["chooseDialogue"].firstMatch
        let gold = app.switches["goldenChoice"].firstMatch
        setSwitch(advance,false)
        setSwitch(choose,true)
        setSwitch(gold,true)
        let timing = app.descendants(matching:.any)["choiceDelay"].firstMatch
        if !timing.isHittable { app.swipeUp() }
        XCTAssertTrue(timing.waitForExistence(timeout:10))
        timing.tap()
        app.buttons["500 毫秒"].firstMatch.tap()
        XCTAssertTrue(timing.waitForExistence(timeout:10))
        XCTAssertTrue(timing.label.contains("500") || (timing.value as? String)?.contains("500") == true)
        evidence("070-阅读等待")
        timing.tap()
        app.buttons["立即"].firstMatch.tap()
        if !advance.isHittable { app.swipeDown() }
        setSwitch(advance,true)
        setSwitch(gold,false)
        setSwitch(choose,false)
    }

    @MainActor
    func testPotDirectionAndFishingCalibration() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages","(zh-Hans)","-AppleLocale","zh_CN","-deviceGuideSeen","YES"]
        app.launch()
        let daily = app.buttons["dailyHome"]
        XCTAssertTrue(daily.waitForExistence(timeout:30))
        if !daily.isHittable { app.swipeUp() }
        daily.tap()
        let pot = app.buttons["potSettings"]
        XCTAssertTrue(app.switches["extraRewards"].firstMatch.waitForExistence(timeout:12))
        if !pot.exists || !pot.isHittable { app.swipeUp() }
        XCTAssertTrue(pot.waitForExistence(timeout:12))
        pot.tap()
        let place = app.switches["placePot"].firstMatch
        XCTAssertTrue(place.waitForExistence(timeout:10))
        XCTAssertFalse(place.isEnabled)
        app.buttons["进入"].firstMatch.tap()
        setSwitch(place,true)
        evidence("070-尘歌壶")
        setSwitch(place,false)
        app.buttons["关闭"].firstMatch.tap()
        XCTAssertFalse(place.isEnabled)
        // On Duo the system back control is sometimes reported as an "Other"
        // element by XCTest. Exercise the standard interactive back gesture.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.006, dy: 0.56)).press(
            forDuration: 0.08, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.86, dy: 0.56)))
        let fish = app.buttons["fishingSettings"]
        if !fish.exists || !fish.isHittable { app.swipeUp() }
        XCTAssertTrue(fish.waitForExistence(timeout:12))
        fish.tap()
        let hook = app.switches["autoHook"].firstMatch
        XCTAssertTrue(hook.waitForExistence(timeout:10))
        XCTAssertFalse(hook.isEnabled)
        let hint = NSPredicate(format:"label CONTAINS %@ OR value CONTAINS %@", "需要学习两个图标","需要学习两个图标")
        XCTAssertTrue(app.descendants(matching:.any).matching(hint).firstMatch.waitForExistence(timeout:8))
        evidence("070-上钩需要标记")
    }

    @MainActor
    func testGiftIconNeedsLearning() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages","(zh-Hans)","-AppleLocale","zh_CN","-deviceGuideSeen","YES"]
        app.launch()
        let daily = app.buttons["dailyHome"]
        XCTAssertTrue(daily.waitForExistence(timeout:30))
        if !daily.isHittable { app.swipeUp() }
        daily.tap()
        let reward = app.switches["extraRewards"].firstMatch
        setSwitch(reward,true)
        let link = app.buttons["giftSettings"]
        XCTAssertTrue(link.waitForExistence(timeout:10))
        link.tap()
        let feature = app.switches["giftIcons"].firstMatch
        XCTAssertTrue(feature.waitForExistence(timeout:10))
        XCTAssertFalse(feature.isEnabled)
        let learn = app.buttons["学习领取图标"]
        XCTAssertTrue(learn.waitForExistence(timeout:8))
        learn.tap()
        let picker = app.descendants(matching:.any).matching(
            NSPredicate(format:"label CONTAINS %@", "奖励页完整标题")).firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout:10))
        evidence("070-礼物学习")
    }

    @MainActor
    func testPickupAllAndHeight() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-deviceGuideSeen", "YES"]
        app.launch()
        XCTAssertTrue(app.buttons["设置"].waitForExistence(timeout: 30))
        app.buttons["设置"].tap()
        let link = app.buttons["pickupSettings"]
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        if !link.isHittable { app.swipeUp() }
        link.tap()
        let batch = app.buttons["全拾取"]
        XCTAssertTrue(batch.waitForExistence(timeout: 8))
        batch.tap()
        XCTAssertTrue(batch.isSelected)
        let height = app.descendants(matching: .any)["pickupHeight"].firstMatch
        XCTAssertTrue(height.waitForExistence(timeout: 8))
        evidence("061-全拾取")
        height.tap()
        app.buttons["再高一点"].firstMatch.tap()
        XCTAssertTrue(height.waitForExistence(timeout: 8))
        XCTAssertTrue(height.value as? String == "再高一点" || height.label.contains("再高一点"))
        height.tap()
        app.buttons["标准"].firstMatch.tap()
        app.buttons["白名单"].tap()
    }

    @MainActor
    func testBasicControlsAndPersistence() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-deviceGuideSeen", "YES"]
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
        let enter = app.switches["enterExpeditionToggle"].firstMatch
        let close = app.switches["dismissToggle"].firstMatch
        XCTAssertTrue(resend.waitForExistence(timeout: 5))
        XCTAssertFalse(resend.isEnabled)
        XCTAssertTrue(enter.waitForExistence(timeout: 5))
        XCTAssertFalse(enter.isEnabled)
        setSwitch(expedition, true)
        XCTAssertTrue(resend.isEnabled)
        XCTAssertTrue(enter.isEnabled)
        XCTAssertEqual(enter.value as? String, "1")
        setSwitch(enter, false)
        XCTAssertTrue(resend.isEnabled)
        setSwitch(enter, true)
        XCTAssertTrue(close.isEnabled)
        evidence("再派遣开关")
        setSwitch(expedition, false)
        XCTAssertFalse(resend.isEnabled)
        XCTAssertFalse(enter.isEnabled)
        XCTAssertFalse(close.isEnabled)
    }
}
