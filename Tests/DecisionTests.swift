import XCTest
@testable import TouchCore

final class DecisionTests: XCTestCase {
    let item = Label("薄荷", 0.95, CGRect(x: 0.621, y: 0.48, width: 0.064, height: 0.038))
    let text = Label("沿着小路走吧", 1, CGRect(x: 0.33, y: 0.83, width: 0.28, height: 0.046))
    let option = Label("继续前进", 1, CGRect(x: 0.63, y: 0.39, width: 0.11, height: 0.04))

    func testWhitelistIsExactAndSpatial() {
        var s = Settings()
        var obs = Observation()
        obs.items = [item]
        XCTAssertEqual(Detector.decide(obs, settings: s).action?.kind, .pickup)
        for label in [Label("薄荷糖", 1, item.rect), Label("薄荷", 0.15, item.rect),
                      Label("薄荷", 1, text.rect), Label("购买薄荷", 1, item.rect)] {
            obs.items = [label]
            XCTAssertNil(Detector.decide(obs, settings: s).action)
        }
        s.allowedItems = ["购买薄荷"]
        XCTAssertNil(Detector.decide(obs, settings: s).action)
        s.allowedItems = []
        obs.items = [item]
        XCTAssertNil(Detector.decide(obs, settings: s).action)
    }

    func testDialogueNeedsHeaderAndTextAndNeverFallsThroughToPickup() {
        var obs = Observation()
        let s = Settings()
        obs.header = [Label("自动播放", 1, .zero)]
        obs.items = [item]
        XCTAssertNil(Detector.decide(obs, settings: s).action)
        obs.dialogue = [text]
        XCTAssertEqual(Detector.decide(obs, settings: s).action?.kind, .advance)
        obs.hasWorldAnchor = true
        XCTAssertNil(Detector.decide(obs, settings: s).action)
    }

    func testOptionsRequireExplicitOptInAndCompleteMatching() {
        var s = Settings()
        var obs = Observation()
        obs.hasDialogueAnchor = true
        obs.dialogue = [text]
        obs.options = [option]
        XCTAssertNil(Detector.decide(obs, settings: s).action)
        s.choiceEnabled = true
        XCTAssertNil(Detector.decide(obs, settings: s).action)
        obs.markedOptions = [option]
        XCTAssertEqual(Detector.decide(obs, settings: s).action?.point, option.rect.middle)
        obs.options.append(Label("我再想想", 1, option.rect))
        XCTAssertNil(Detector.decide(obs, settings: s).action)
        obs.options = [Label("确认兑换", 1, option.rect)]
        obs.markedOptions = obs.options
        XCTAssertNil(Detector.decide(obs, settings: s).action)
    }

    private func stamp(_ t: Double, rev: UInt64 = 1) throws -> FrameStamp {
        let space = try TouchSpace(pixels: CGSize(width: 2400, height: 1080), points: CGSize(width: 800, height: 360), revision: rev)
        return FrameStamp(target: Region.china.rawValue, space: space, generation: 1, capturedAt: t)
    }

    func testStaleFrameFocusLockRotationAndSessionChange() throws {
        let a = try stamp(1), b = try stamp(1, rev: 2)
        XCTAssertTrue(a.stillValid(bundle: a.target, current: a.space, generation: 1, now: 1.3, locked: false))
        XCTAssertFalse(a.stillValid(bundle: nil, current: a.space, generation: 1, now: 1.3, locked: false))
        XCTAssertFalse(a.stillValid(bundle: "com.apple.Preferences", current: a.space, generation: 1, now: 1.3, locked: false))
        XCTAssertFalse(a.stillValid(bundle: a.target, current: b.space, generation: 1, now: 1.3, locked: false))
        XCTAssertFalse(a.stillValid(bundle: a.target, current: a.space, generation: 2, now: 1.3, locked: false))
        XCTAssertFalse(a.stillValid(bundle: a.target, current: a.space, generation: 1, now: 5, locked: false))
        XCTAssertFalse(a.stillValid(bundle: a.target, current: a.space, generation: 1, now: 1.3, locked: true))
    }

    func testPreviewDoesNotArmAndLiveNeedsCalibration() throws {
        let s = Settings()
        var obs = Observation()
        obs.items = [item]
        let frame = Detector.decide(obs, settings: s)
        var live = SessionPolicy(settings: s, armed: true)
        var preview = SessionPolicy(settings: s, armed: false)
        for t in [1.0, 1.5, 2.0] {
            if case .tap = live.consider(frame, stamp: try stamp(t), now: t) { XCTFail("未标定不能点击") }
            if case .tap = preview.consider(frame, stamp: try stamp(t), now: t) { XCTFail("预览不能点击") }
        }
    }

    func testRepeatedTargetsStopAndRearm() throws {
        var obs = Observation()
        obs.items = [item]
        obs.hasWorldAnchor = true
        let s = Settings()
        let hit = Detector.decide(obs, settings: s)
        let empty = Detector.decide(Observation(), settings: s)
        var policy = SessionPolicy(settings: s, armed: true)
        var count = 0
        for t in 0...12 {
            let now = Double(t) / 2
            if case .tap = policy.consider(hit, stamp: try stamp(now), now: now) { count += 1 }
        }
        XCTAssertEqual(count, 3)
        for t in [7.0, 7.3] { _ = policy.consider(empty, stamp: try stamp(t), now: t) }
        _ = policy.consider(hit, stamp: try stamp(8), now: 8)
        XCTAssertEqual(policy.consider(hit, stamp: try stamp(8.3), now: 8.3), .tap(hit.action!))
    }

    func testDuplicateAndOldFramesDoNotCompletePair() throws {
        var obs = Observation()
        obs.items = [item]
        obs.hasWorldAnchor = true
        let hit = Detector.decide(obs, settings: Settings())
        var policy = SessionPolicy(settings: Settings(), armed: true)
        for (t, now) in [(1.0, 1.0), (1, 1.1), (1.3, 4.1), (4.2, 4.2)] {
            if case .tap = policy.consider(hit, stamp: try stamp(t), now: now) { XCTFail("错误复核") }
        }
    }

    func testPreviewUsesTheSameCooldownAndRepeatLimit() throws {
        let settings = Settings()
        var obs = Observation()
        obs.items = [item]
        let hit = Detector.decide(obs, settings: settings)
        var policy = SessionPolicy(settings: settings, armed: false)
        var proposed = 0
        for n in 0...25 {
            let now = Double(n) / 10
            if case .preview = policy.consider(hit, stamp: try stamp(now), now: now) { proposed += 1 }
        }
        XCTAssertEqual(proposed, 3)
    }

    func testCloudAndLocalSessionsAreIsolated() throws {
        let a = try stamp(1)
        XCTAssertFalse(a.stillValid(bundle: Region.chinaCloud.rawValue, current: a.space,
                                    generation: 1, now: 1.2, locked: false))
        XCTAssertTrue(Layout.supportsInnerScreen(CGSize(width: 2853, height: 2007)))
        XCTAssertFalse(Layout.supportsInnerScreen(CGSize(width: 2556, height: 1179)))
        XCTAssertThrowsError(try TouchSpace(pixels: CGSize(width: 2853, height: 2007),
                                           points: CGSize(width: 932, height: 430), revision: 42))
    }

    func testChoiceResolutionAndAmbiguousOption() {
        var s = Settings()
        XCTAssertEqual(s.livePixelLimit, 1600)
        s.choiceEnabled = true
        XCTAssertEqual(s.livePixelLimit, 3200)
        var obs = Observation()
        obs.hasDialogueAnchor = true
        obs.dialogue = [text]
        obs.options = [Label("没看清", 0.3, option.rect), option]
        obs.markedOptions = obs.options
        XCTAssertNil(Detector.decide(obs, settings: s).action)
        s.dialogueEnabled = false
        XCTAssertEqual(s.livePixelLimit, 1600)
    }
}
