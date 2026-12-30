import XCTest
@testable import TouchCore

final class DialogueTimingTests: XCTestCase {
    private let config = Settings()
    private let textRect = CGRect(x: 0.32, y: 0.83, width: 0.32, height: 0.04)

    private func stamp(_ time: Double, bundle: String? = nil) throws -> FrameStamp {
        let space = try TouchSpace(pixels: CGSize(width: 1138, height: 801), points: CGSize(width: 951, height: 669), revision: 1)
        return FrameStamp(target: bundle ?? config.region.rawValue, space: space, generation: 12, capturedAt: time)
    }

    private func advance(_ text: String) -> Analysis {
        var observation = Observation()
        observation.hasDialogueAnchor = true
        observation.dialogue = [Label(text, 1, textRect)]
        return Detector.decide(observation, settings: config)
    }

    func testAdvanceOnFirstFrameButNotEveryFrame() throws {
        var policy = SessionPolicy(settings: config, armed: true)
        let lines = [advance("已经"), advance("已经可"), advance("已经可以"), advance("已经可以出发")]
        var taps = [Int]()
        for (i, t) in [0.0, 0.15, 0.32, 0.41].enumerated() {
            if case .tap = policy.consider(lines[i], stamp: try stamp(t), now: t + 0.03) { taps.append(i) }
        }
        XCTAssertEqual(taps, [0, 2])
    }

    func testAdvanceStillRequiresFreshFrameAndTarget() throws {
        var policy = SessionPolicy(settings: config, armed: true)
        let action = advance("已启程")
        if case .tap = policy.consider(action, stamp: try stamp(0), now: 2) { XCTFail("过期画面") }
        if case .tap = policy.consider(action, stamp: try stamp(2, bundle: "outside"), now: 2.1) { XCTFail("错误前台") }
        XCTAssertEqual(policy.consider(action, stamp: try stamp(3), now: 3), .tap(action.action!))
        if case .tap = policy.consider(action, stamp: try stamp(3), now: 3.5) { XCTFail("重复帧") }
    }

    func testOCRAloneCannotTurnIntoAutomaticTouches() throws {
        var observation = Observation()
        observation.header = [Label("自动播放", 1, .zero)]
        observation.dialogue = [Label("普通台词", 1, textRect)]
        let result = Detector.decide(observation, settings: config)
        var policy = SessionPolicy(settings: config, armed: true)
        for t in [0.0, 0.5, 1] {
            if case .tap = policy.consider(result, stamp: try stamp(t), now: t) { XCTFail("仅文字不应点按") }
        }
    }

    func testBranchBeforeCaptionAndStillNeedsTwoFrames() throws {
        var obs = Observation()
        obs.hasDialogueAnchor = true
        obs.options = [Label("继续", 1, CGRect(x: 0.64, y: 0.38, width: 0.11, height: 0.04))]
        obs.markedOptions = obs.options
        XCTAssertNil(Detector.decide(obs, settings: config).action)
        var settings = config
        settings.choiceEnabled = true
        let choice = Detector.decide(obs, settings: settings)
        XCTAssertEqual(choice.action?.kind, .choose)
        var policy = SessionPolicy(settings: settings, armed: true)
        if case .tap = policy.consider(choice, stamp: try stamp(0), now: 0) { XCTFail("分支仍需复核") }
        XCTAssertEqual(policy.consider(choice, stamp: try stamp(0.3), now: 0.3), .tap(choice.action!))
    }

    func testNoExtraClicksOnFrozenCaptionOrPreview() throws {
        let action = advance("保持话面不变")
        for armed in [false, true] {
            var policy = SessionPolicy(settings: config, armed: armed)
            var emitted = 0
            for t in 0...8 {
                let time = Double(t) / 2
                switch policy.consider(action, stamp: try stamp(time), now: time) {
                case .tap: XCTAssertTrue(armed); emitted += 1
                case .preview: XCTAssertFalse(armed); emitted += 1
                case .waiting: break
                }
            }
            XCTAssertEqual(emitted, 3)
        }
    }

    func testDuoAspectDetectionForBothScreens() {
        for (w,h) in [(2853,2007), (2007,2853), (1138,801), (2034,1398), (1138,782), (1600,1100)] {
            XCTAssertTrue(Layout.supportsDuoDialogue(CGSize(width: w, height: h)))
        }
        XCTAssertFalse(Layout.supportsDuoDialogue(.zero))
        XCTAssertFalse(Layout.supportsDuoDialogue(CGSize(width: 1920, height: 1080)))
        XCTAssertFalse(Layout.supportsDuoDialogue(CGSize(width: 2556, height: 1179)))
    }
}
