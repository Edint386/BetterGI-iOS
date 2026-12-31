import XCTest
@testable import TouchCore

final class GuildAndPerformanceTests: XCTestCase {
    private var settings: Settings {
        var s = Settings()
        s.region = .chinaCloud
        s.basics.expeditions = true
        s.basics.redispatch = true
        s.basics.investigate = true
        s.basics.chests = true
        s.basics.teleport = true
        return s
    }

    private func stamp(_ time: Double) throws -> FrameStamp {
        let size = CGSize(width: 2853, height: 2007)
        return FrameStamp(target: Region.chinaCloud.rawValue,
                          space: try TouchSpace(pixels: size, points: size, revision: 1),
                          generation: 1, capturedAt: time)
    }

    private func guild(_ s: Settings) -> Analysis {
        var obs = Observation()
        obs.hasDialogueAnchor = true
        obs.guildMenu = true
        obs.guildEntry = Label("探索派遣", 0.92, CGRect(x: 0.66, y: 0.44, width: 0.08, height: 0.03))
        return Detector.decide(obs, settings: s)
    }

    private func item(_ title: String, trusted: Bool = true) -> Analysis {
        var obs = Observation()
        obs.hasWorldAnchor = true
        obs.items = [Label(title, 0.92, CGRect(x: 0.62, y: 0.48, width: 0.07, height: 0.03))]
        if trusted { obs.verifiedWorldRows = obs.items }
        return Detector.decide(obs, settings: settings)
    }

    func testOpenGuildIsSeparateFromOrdinaryChoicesAndFromClaim() throws {
        var s = settings
        s.dialogueEnabled = false
        s.choiceEnabled = false
        let result = guild(s)
        XCTAssertEqual(result.action?.kind, .openExpedition)
        var policy = SessionPolicy(settings: s, armed: true)
        guard case .waiting = policy.consider(result, stamp: try stamp(1), now: 1.01) else { return XCTFail() }
        let action = try XCTUnwrap(result.action)
        XCTAssertEqual(policy.consider(result, stamp: try stamp(1.2), now: 1.21), .tap(action))
        policy.delivered(action, at: 1.22)
        XCTAssertFalse(policy.awaitingReward(at: 1.3))
        var reward = Observation()
        reward.page = .rewards
        reward.pageLabels = [Label("探索派遣奖励", 1, CGRect(x: 0.4, y: 0.2, width: 0.2, height: 0.03))]
        reward.controls = [Label("再次派遣", 1, CGRect(x: 0.6, y: 0.90, width: 0.05, height: 0.03))]
        let resend = Detector.decide(reward, settings: s)
        XCTAssertEqual(resend.action?.kind, .redispatch)
        for time in [2.0, 2.3, 2.5] {
            guard case .waiting = policy.consider(resend, stamp: try stamp(time), now: time + 0.01)
            else { return XCTFail("进入菜单不能当作已经领取") }
        }
    }

    func testGuildNeedsExactEntryAndRespectsPauseAndSettings() {
        var s = settings
        s.choiceEnabled = true
        var obs = guild(s).observation
        for name in ["领取「每日委托」奖励", "领取「冒险等阶」奖励", "探索派遣奖励", "派遣", "再见。"] {
            obs.guildEntry = Label(name, 1, CGRect(x: 0.66, y: 0.44, width: 0.08, height: 0.03))
            XCTAssertNil(Detector.decide(obs, settings: s).action)
        }
        obs = guild(s).observation
        obs.hasDialogueAnchor = false
        XCTAssertNil(Detector.decide(obs, settings: s).action)
        obs = guild(s).observation
        obs.hasWorldAnchor = true
        XCTAssertNil(Detector.decide(obs, settings: s).action)
        s.basics.enterExpeditions = false
        XCTAssertNil(guild(s).action)
        s.basics.enterExpeditions = true
        s.basics.expeditions = false
        XCTAssertNil(guild(s).action)
        s.basics.expeditions = true
        for key in ["凯瑟琳","探索","派遣"] {
            s.basics.pauseWords = [key]
            XCTAssertNil(guild(s).action)
        }
    }

    func testGuildSettingMigratesAndCanBeTurnedOffIndependently() throws {
        var s = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings))
        XCTAssertTrue(s.basics.enterExpeditions)
        s.basics.enterExpeditions = false
        let reloaded = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s))
        XCTAssertTrue(reloaded.basics.expeditions && reloaded.basics.redispatch)
        XCTAssertFalse(reloaded.basics.enterExpeditions)
        XCTAssertFalse(Settings().basics.expeditions)
    }

    func testOnlyVerifiedWorldRowsSkipWaitingForAnotherFrame() throws {
        for name in ["调查", "普通的宝箱", "薄荷"] {
            var policy = SessionPolicy(settings: settings, armed: true)
            let strong = item(name)
            let action = try XCTUnwrap(strong.action)
            XCTAssertEqual(policy.consider(strong, stamp: try stamp(0), now: 0.01), .tap(action))
            XCTAssertNotEqual(policy.consider(strong, stamp: try stamp(0.12), now: 0.14), .tap(action))
            let weak = item(name, trusted: false)
            policy = SessionPolicy(settings: settings, armed: true)
            guard case .waiting = policy.consider(weak, stamp: try stamp(0), now: 0.01) else { return XCTFail() }
            XCTAssertEqual(policy.consider(weak, stamp: try stamp(0.2), now: 0.22), .tap(action))
        }
    }

    func testDifferentWorldTargetWaitsOnlyForShortTransition() throws {
        var p = SessionPolicy(settings: settings, armed: true)
        let a = item("调查"), b = item("普通的宝箱"), c = item("薄荷")
        XCTAssertEqual(p.consider(a, stamp: try stamp(0), now: 0.01), .tap(try XCTUnwrap(a.action)))
        guard case .waiting = p.consider(b, stamp: try stamp(0.1), now: 0.12) else { return XCTFail() }
        XCTAssertEqual(p.consider(b, stamp: try stamp(0.26), now: 0.27), .tap(try XCTUnwrap(b.action)))
        XCTAssertEqual(p.consider(c, stamp: try stamp(0.49), now: 0.50), .tap(try XCTUnwrap(c.action)))
        guard case .waiting = p.consider(c, stamp: try stamp(0.80), now: 0.81) else { return XCTFail() }
    }

    func testFastDecisionsStillRespectFreshnessTargetAndExclusions() throws {
        let result = item("薄荷")
        var p = SessionPolicy(settings: settings, armed: true)
        let old = try stamp(0)
        guard case .waiting = p.consider(result, stamp: old, now: 1.26) else { return XCTFail() }
        XCTAssertFalse(old.stillValid(bundle: nil, current: old.space, generation: 1, now: 0.1, locked: false))
        XCTAssertFalse(old.stillValid(bundle: old.target, current: old.space, generation: 2, now: 0.1, locked: false))
        XCTAssertFalse(old.stillValid(bundle: old.target, current: old.space, generation: 1, now: 0.1, locked: true))
        var s = settings
        s.basics.excludedItems = ["薄荷"]
        XCTAssertNil(Detector.decide(result.observation, settings: s).action)
        let action = try XCTUnwrap(result.action)
        var preview = SessionPolicy(settings: settings, armed: false)
        XCTAssertEqual(preview.consider(result, stamp: try stamp(3), now: 3), .preview(action))
    }

    func testManualWorldMarkerDoesNotTakeThePresetShortcut() throws {
        var s = settings
        let marker = #"{"role":"world","patch":[0.04,0.05],"aspect":1.4215,"center":[0.04,0.05]}"#
        s.saveAnchor(try JSONDecoder().decode(Anchor.self, from: Data(marker.utf8)))
        var p = SessionPolicy(settings: s, armed: true)
        let frame = item("调查")
        guard case .waiting = p.consider(frame, stamp: try stamp(0.4), now: 0.41) else { return XCTFail() }
        XCTAssertEqual(p.consider(frame, stamp: try stamp(0.65), now: 0.66), .tap(try XCTUnwrap(frame.action)))
    }

    func testTeleportFirstFrameOnlyWithPanelAndTitleConfirmed() throws {
        var obs = Observation()
        obs.page = .waypoint
        obs.pageLabels = [Label("传送锚点", 1, CGRect(x: 0.70, y: 0.02, width: 0.13, height: 0.04))]
        obs.controls = [Label("传送", 1, CGRect(x: 0.8, y: 0.91, width: 0.1, height: 0.035))]
        obs.verifiedMapPanel = true
        for verified in [false, true] {
            obs.verifiedWaypoint = verified
            var p = SessionPolicy(settings: settings, armed: true)
            let result = Detector.decide(obs, settings: settings)
            let choice = p.consider(result, stamp: try stamp(1), now: 1.1)
            XCTAssertEqual(choice == .tap(try XCTUnwrap(result.action)), verified)
        }
        obs.controls.append(Label("消耗", 1, CGRect(x: 0.6, y: 0.9, width: 0.04, height: 0.04)))
        XCTAssertNil(Detector.decide(obs, settings: settings).action)
    }

    func testModeDefaultsAndStopOrigins() {
        XCTAssertEqual(BackgroundMode.selected(nil), .mixedAudio)
        XCTAssertEqual(BackgroundMode.selected("system"), .system)
        XCTAssertEqual(BackgroundMode.selected("mixedAudio"), .mixedAudio)
        XCTAssertEqual(BackgroundMode.selected("unknown"), .system)
        for end in [SessionEnd.manual, .activityStop, .systemStop] { XCTAssertTrue(end.completed) }
        for end in [SessionEnd.expired, .denied, .preparation, .unreadable, .uncertainTouch, .interrupted] {
            XCTAssertFalse(end.completed)
            XCTAssertFalse(end.message.isEmpty)
        }
    }

    func testRecognizingTextHandlesNonVisionDomainsWithoutRetainingDetails() throws {
        for domain in ["VNErrorDomain", "TextRecognition.CRImageReaderError", "com.apple.CoreML"] {
            XCTAssertThrowsError(try TextRecognitionFailure.perform {
                throw NSError(domain: domain, code: 13, userInfo: [NSLocalizedDescriptionKey: "private frame"])
            }) { error in
                XCTAssertEqual((error as? TextRecognitionFailure)?.code, 13)
                XCTAssertFalse(error.localizedDescription.contains("private frame"))
            }
        }
        var p = SessionPolicy(settings: settings, armed: true)
        let a = guild(settings)
        guard case .waiting = p.consider(a, stamp: try stamp(1), now: 1.01) else { return XCTFail() }
        p.invalidateFrames()
        guard case .waiting = p.consider(a, stamp: try stamp(1.2), now: 1.21) else { return XCTFail() }
        XCTAssertEqual(p.consider(a, stamp: try stamp(1.4), now: 1.41), .tap(try XCTUnwrap(a.action)))
    }
}
