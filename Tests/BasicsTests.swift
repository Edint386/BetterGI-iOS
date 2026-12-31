import Foundation
import XCTest
@testable import TouchCore

final class BasicsTests: XCTestCase {
    func mark(_ label: String, _ x: CGFloat, _ y: CGFloat, confidence: Double = 1) -> Label {
        Label(label, confidence, CGRect(x: x - 0.05, y: y - 0.02, width: 0.1, height: 0.04))
    }

    func frame(_ t: Double) throws -> FrameStamp {
        let size = CGSize(width: 1800, height: 840)
        let space = try TouchSpace(pixels: size, points: size, revision: 1)
        return FrameStamp(target: Region.china.rawValue, space: space, generation: 1, capturedAt: t)
    }

    var configured: Settings {
        var s = Settings()
        s.basics.teleport = true
        s.basics.mail = true
        s.basics.battlePass = true
        s.basics.expeditions = true
        s.basics.redispatch = true
        s.basics.dismissRewards = true
        s.basics.chests = true
        s.basics.investigate = true
        return s
    }

    func page(_ page: GamePage, title: String, button: String, x: CGFloat, y: CGFloat = 0.90) -> Observation {
        var obs = Observation()
        obs.page = page
        let tx: CGFloat = page == .waypoint ? 0.78 : (page == .rewards ? 0.5 : 0.14)
        obs.pageLabels = [mark(title, tx, page == .rewards ? 0.24 : 0.06)]
        obs.controls = [mark(button, x, y)]
        return obs
    }

    func testUpgradeKeepsV1Preferences() throws {
        var old = Settings()
        old.region = .chinaCloud
        old.allowedItems = ["草莓", "松茸"]
        old.seconds = 120
        old.choiceEnabled = true
        old.pickupEnabled = false
        old.anchors[.world] = try JSONDecoder().decode(Anchor.self, from: Data(
            #"{"role":"world","patch":[0.04,0.05],"aspect":1.4215,"center":[0.05,0.05]}"#.utf8))
        let encoded = try JSONEncoder().encode(old)
        XCTAssertFalse(String(decoding: encoded, as: UTF8.self).contains("additional"))
        var s = try JSONDecoder().decode(Settings.self, from: encoded)
        XCTAssertEqual(s.allowedItems, old.allowedItems)
        XCTAssertEqual(s.anchors[.world]?.center, old.anchors[.world]?.center)
        XCTAssertEqual(s.region, .chinaCloud)
        XCTAssertEqual(s.seconds, 120)
        XCTAssertTrue(s.choiceEnabled)
        XCTAssertFalse(s.pickupEnabled)
        XCTAssertTrue(s.basics.enabledTitles.isEmpty)
        s.basics.chests = true
        s.basics.choiceOrder = .keywords
        let result = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s))
        XCTAssertTrue(result.basics.chests)
        XCTAssertEqual(result.basics.choiceOrder, .keywords)
        XCTAssertEqual(result.anchors[.world]?.center, old.anchors[.world]?.center)
    }

    func testNoWorldMarkStillAllowsPageOnly() {
        var s = configured
        s.dialogueEnabled = false
        let current = s.active(armed: true, screen: CGSize(width: 1920, height: 1080))
        XCTAssertFalse(current.needsWorld)
        XCTAssertTrue(current.hasActions)
        XCTAssertTrue(current.basics.teleport)
        XCTAssertTrue(current.basics.mail)
        XCTAssertTrue(s.active(armed: false, screen: CGSize(width: 1920, height: 1080)).needsWorld)
    }

    func testChestAndInvestigationCannotLeakThroughWhitelist() {
        var obs = Observation()
        obs.hasWorldAnchor = true
        var s = Settings()
        for name in ["调查", "精致的宝箱", "地脉之花", "开启挑战", "调查机关", "提交物品"] {
            s.allowedItems = [name]
            obs.items = [mark(name, 0.66, 0.48)]
            XCTAssertNil(Detector.decide(obs, settings: s).action)
        }
        s.pickupEnabled = false
        s.basics.chests = true
        s.basics.investigate = true
        for title in Layout.standard.chestNames {
            obs.items = [mark(title, 0.68, 0.5)]
            XCTAssertEqual(Detector.decide(obs, settings: s).action?.kind, .chest)
        }
        obs.items = [mark("调查", 0.68, 0.5)]
        XCTAssertEqual(Detector.decide(obs, settings: s).action?.kind, .investigate)
        s.basics.excludedItems = ["调查"]
        XCTAssertNil(Detector.decide(obs, settings: s).action)
    }

    func testMultipleWorldRowsAndBlacklist() {
        var obs = Observation()
        obs.hasWorldAnchor = true
        var s = configured
        s.basics.excludedItems = ["苹果"]
        obs.items = [mark("日落果", 0.66, 0.65), mark("苹果", 0.65, 0.34),
                     mark("薄荷", 0.66, 0.5), mark("普通宝箱", 0.64, 0.41, confidence: 0.3)]
        XCTAssertEqual(Detector.decide(obs, settings: s).action?.label, "薄荷")
        XCTAssertEqual(Set(Layout.standard.commonMaterials).count, Layout.standard.commonMaterials.count)
        XCTAssertTrue(Layout.standard.commonMaterials.contains("晶核"))
    }

    func testNonPickupWorldActionsRequireMarkTwoFramesAndOnlyOneTouch() throws {
        var obs = Observation()
        obs.items = [mark("调查", 0.66, 0.48)]
        var policy = SessionPolicy(settings: configured, armed: true)
        let noMark = Detector.decide(obs, settings: configured)
        for t in [1.0, 1.4] {
            if case .tap = policy.consider(noMark, stamp: try frame(t), now: t) { XCTFail() }
        }
        obs.hasWorldAnchor = true
        let hit = Detector.decide(obs, settings: configured)
        policy.invalidateFrames()
        if case .tap = policy.consider(hit, stamp: try frame(2), now: 2) { XCTFail() }
        XCTAssertEqual(policy.consider(hit, stamp: try frame(2.5), now: 2.5), .tap(hit.action!))
        for t in [3.5, 4.1, 5.0] {
            if case .tap = policy.consider(hit, stamp: try frame(t), now: t) { XCTFail() }
        }
    }

    func testChoiceModesAndPriority() {
        var s = Settings()
        s.choiceEnabled = true
        var obs = Observation()
        obs.hasDialogueAnchor = true
        let first = mark("继续前进", 0.66, 0.36), last = mark("稍后再聊", 0.68, 0.57)
        obs.options = [last, first]
        obs.markedOptions = obs.options
        XCTAssertEqual(Detector.decide(obs, settings: s).action?.label, last.text)
        s.basics.choiceOrder = .first
        XCTAssertEqual(Detector.decide(obs, settings: s).action?.label, first.text)
        s.basics.choiceOrder = .keywords
        XCTAssertNil(Detector.decide(obs, settings: s).action)
        s.basics.preferredWords = ["稍后", "前进"]
        XCTAssertEqual(Detector.decide(obs, settings: s).action?.label, last.text)
        s.basics.pauseWords = ["前进"]
        XCTAssertNil(Detector.decide(obs, settings: s).action)
        s.basics.pauseWords = []
        s.basics.choiceOrder = .single
        XCTAssertNil(Detector.decide(obs, settings: s).action)
        obs.options = [first]
        obs.markedOptions = obs.options
        XCTAssertEqual(Detector.decide(obs, settings: s).action?.label, first.text)
    }

    func testUnsafeOrAmbiguousChoicesPauseAll() {
        var s = Settings()
        s.choiceEnabled = true
        s.basics.preferredWords = ["现在"]
        var obs = Observation()
        obs.hasDialogueAnchor = true
        for option in ["现在出发", "马上购买", "确认", "消耗树脂"] {
            obs.options = [mark("现在走吧", 0.64, 0.4), mark(option, 0.66, 0.55)]
            obs.markedOptions = obs.options
            XCTAssertNil(Detector.decide(obs, settings: s).action)
        }
    }

    func testPagesNeedExactTitleButtonAndLocation() {
        for (type, title, button, x, kind) in [
            (GamePage.waypoint, "传送锚点", "传送", 0.81, ActionKind.teleport),
            (.waypoint, "七天神像", "传送", 0.81, .teleport),
            (.mail, "邮件", "全部领取", 0.17, .mail),
            (.battlePass, "纪行", "一键领取", 0.83, .battlePass),
            (.expedition, "探索派遣", "全部领取", 0.16, .expedition),
            (.rewards, "获得奖励", "再次派遣", 0.65, .redispatch),
            (.rewards, "获得物品", "点击空白区域继续", 0.5, .dismissReward)
        ] {
            var obs = page(type, title: title, button: button, x: x)
            XCTAssertNil(Detector.decide(obs, settings: Settings()).action)
            XCTAssertEqual(Detector.decide(obs, settings: configured).action?.kind, kind)
            obs.controls = [mark(button, x, 0.4)]
            XCTAssertNil(Detector.decide(obs, settings: configured).action)
            obs.controls = [mark(button, x, 0.9, confidence: 0.3)]
            XCTAssertNil(Detector.decide(obs, settings: configured).action)
            obs.controls = [mark(button, x, 0.9), mark("购买", 0.2, 0.91)]
            XCTAssertNil(Detector.decide(obs, settings: configured).action)
            obs.controls = [mark(button, x, 0.9)]
            obs.pageLabels = [mark("活动奖励", 0.1, 0.05)]
            XCTAssertNil(Detector.decide(obs, settings: configured).action)
        }
    }

    func testDuplicateOrOverlappingPageControlsAreRejected() {
        var obs = page(.waypoint, title: "传送锚点", button: "传送", x: 0.83)
        obs.controls.append(mark("传送", 0.77, 0.90))
        XCTAssertNil(Detector.decide(obs, settings: configured).action)
        obs.controls.removeLast()
        obs.hasDialogueAnchor = true
        XCTAssertNil(Detector.decide(obs, settings: configured).action)
        obs.hasDialogueAnchor = false
        obs.hasWorldAnchor = true
        XCTAssertNil(Detector.decide(obs, settings: configured).action)
    }

    func testClaimMustActuallyBeDispatchedBeforeFollowup() throws {
        let collect = Detector.decide(page(.expedition, title: "探索派遣", button: "全部领取", x: 0.14), settings: configured)
        let re = Detector.decide(page(.rewards, title: "获得奖励", button: "再次派遣", x: 0.60), settings: configured)
        let mail = Detector.decide(page(.mail, title: "邮件", button: "全部领取", x: 0.16), settings: configured)
        var policy = SessionPolicy(settings: configured, armed: true)
        _ = policy.consider(collect, stamp: try frame(1), now: 1)
        XCTAssertEqual(policy.consider(collect, stamp: try frame(1.5), now: 1.5), .tap(collect.action!))
        XCTAssertFalse(policy.awaitingReward(at: 2))
        policy.delivered(mail.action!, at: 2)
        for t in [2.5, 2.8] {
            if case .tap = policy.consider(re, stamp: try frame(t), now: t) { XCTFail("邮件领取不能触发再次派遣") }
        }
        policy.delivered(collect.action!, at: 3)
        _ = policy.consider(re, stamp: try frame(3.2), now: 3.2)
        XCTAssertEqual(policy.consider(re, stamp: try frame(3.4), now: 3.4), .tap(re.action!))
        policy.delivered(re.action!, at: 3.5)
        XCTAssertFalse(policy.awaitingReward(at: 4))
    }

    func testExpiredOrInterruptedClaimAndPreviewNeverAuthorizeTaps() throws {
        let mail = Detector.decide(page(.mail, title: "邮件", button: "全部领取", x: 0.16), settings: configured)
        let close = Detector.decide(page(.rewards, title: "获得物品", button: "点击空白区域继续", x: 0.5), settings: configured)
        for armed in [false, true] {
            var p = SessionPolicy(settings: configured, armed: armed)
            p.delivered(mail.action!, at: 0)
            XCTAssertFalse(p.awaitingReward(at: 12))
            p.invalidateFrames()
            XCTAssertFalse(p.awaitingReward(at: 1))
            for t in [1.0, 1.5] {
                if case .waiting = p.consider(close, stamp: try frame(t), now: t) {} else { XCTFail() }
            }
        }
    }

    func testLayoutErrorBreaksTwoFrameChain() throws {
        var policy = SessionPolicy(settings: configured, armed: true)
        let action = Detector.decide(page(.waypoint, title: "传送锚点", button: "传送", x: 0.86), settings: configured)
        _ = policy.consider(action, stamp: try frame(1), now: 1)
        policy.invalidateFrames()
        if case .tap = policy.consider(action, stamp: try frame(1.4), now: 1.4) { XCTFail() }
        XCTAssertEqual(policy.consider(action, stamp: try frame(1.7), now: 1.7), .tap(action.action!))
    }

    func testHighConfidenceLookalikeCannotTurnAnUnreadableRowIntoAChest() {
        var world = Observation()
        world.hasWorldAnchor = true
        let faint = mark("精致宝", 0.66, 0.50, confidence: 0.30)
        for text in ["精致的宝籍", "精致宝簯", "精致宝稲"] {
            let incorrect = mark(text, 0.66, 0.50)
            world.items = Detector.refinedWorldLabels([faint], alternate: [incorrect], layout: .standard)
            XCTAssertEqual(world.items, [faint])
            XCTAssertNil(Detector.decide(world, settings: configured).action)
            world.items = [incorrect]
            XCTAssertNil(Detector.decide(world, settings: configured).action)
        }
        world.items = [mark("精致的宝箱", 0.66, 0.50)]
        XCTAssertEqual(Detector.decide(world, settings: configured).action?.kind, .chest)
    }

    func testTextRefinementRequiresSameRowAndExactInteractionName() {
        let blurred = mark("精致的宝簯",0.67,0.5,confidence: 0.3)
        let exact = mark("精致的宝箱",0.67,0.501)
        let template = Layout.standard
        XCTAssertEqual(Detector.refinedWorldLabels([blurred], alternate: [exact], layout: template), [exact])
        for other in [mark("精致的宝箱",0.67,0.59), mark("精致的宝箱",0.81,0.5),
                      mark("精致的宝箱",0.67,0.5,confidence: 0.3), mark("精致的宝",0.67,0.5),
                      mark("开启机关",0.67,0.5)] {
            XCTAssertEqual(Detector.refinedWorldLabels([blurred], alternate: [other], layout: template), [blurred])
        }
        XCTAssertEqual(Detector.refinedWorldLabels([blurred], alternate: [exact, exact], layout: template), [blurred])
        let sure = mark("阅读",0.67,0.5)
        XCTAssertEqual(Detector.refinedWorldLabels([sure], alternate: [exact], layout: template), [sure])
    }
}
