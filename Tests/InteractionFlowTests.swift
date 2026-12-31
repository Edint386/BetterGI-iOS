import CoreGraphics
import XCTest

@testable import TouchCore

final class InteractionFlowTests: XCTestCase {
    private var config: Settings {
        var s = Settings()
        s.region = .chinaCloud
        s.choiceEnabled = true
        s.basics.teleport = true
        s.tools.dailyReward = true
        s.basics.dismissRewards = true
        s.basics.expeditions = true
        return s
    }

    private func label(_ text: String, _ y: Double, x: Double = 0.72) -> Label {
        Label(text, 0.95, CGRect(x: x - 0.06, y: y - 0.016, width: 0.12, height: 0.032))
    }

    private func options(_ words: [String] = ["第一条", "第二条", "第三条"]) -> Observation {
        var o = Observation()
        o.hasDialogueAnchor = true
        o.options = words.enumerated().map { label($0.element, 0.38 + Double($0.offset) * 0.07) }
        o.markedOptions = o.options
        return o
    }

    private func frame(_ t: Double) throws -> FrameStamp {
        let size = CGSize(width: 2853, height: 2007)
        return FrameStamp(target: Region.chinaCloud.rawValue, space: try TouchSpace(pixels: size, points: size, revision: 0),
                          generation: 1, capturedAt: t)
    }

    private func result(_ o: Observation, _ s: Settings) -> Analysis { Detector.decide(o, settings: s) }

    func testExistingProfileKeepsOldPacingAndCustomLists() throws {
        var s = config
        s.basics.preferredWords = ["继续"]
        s.basics.pauseWords = ["离开"]
        let data = try JSONEncoder().encode(s)
        let old = try JSONDecoder().decode(Settings.self, from: data)
        XCTAssertTrue(old.basics.advanceDialogue)
        XCTAssertFalse(old.basics.preferHighlighted)
        XCTAssertEqual(old.basics.timing.choiceMS, 0)
        XCTAssertEqual(old.basics.timing.waypointMS, 200)
        XCTAssertEqual(old.basics.timing.panelMS, 50)
        s.basics.timing.hangoutMS = 500
        s.basics.timing.panelMS = 0
        s.basics.advanceDialogue = false
        s.basics.choiceOrder = .random
        let updated = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(updated.basics.choiceOrder, .random)
        XCTAssertEqual(updated.basics.timing.hangoutMS, 500)
        XCTAssertEqual(updated.basics.timing.panelMS, 0)
        XCTAssertFalse(updated.basics.advanceDialogue)
        XCTAssertEqual(updated.basics.pauseWords, ["离开"])
    }

    func testReadingManuallyDoesNotDisableDecisions() throws {
        var s = config
        var o = Observation()
        o.hasDialogueAnchor = true
        o.dialogue = [label("对白还在继续", 0.85, x: 0.5)]
        let stale = result(o, s)
        XCTAssertEqual(stale.action?.kind, .advance)
        s.basics.advanceDialogue = false
        XCTAssertNil(result(o, s).action)
        XCTAssertEqual(result(options(), s).action?.kind, .choose)
        var p = SessionPolicy(settings: s, armed: true)
        XCTAssertEqual(p.consider(stale, stamp: try frame(1), now: 1.2), .waiting("普通对白由你推进"))
    }

    func testGoldPriorityIsExplicitAndCanNeverBypassOtherRules() {
        var s = config
        var o = options()
        o.highlightedOptions = [o.options[1]]
        XCTAssertEqual(result(o, s).action?.label, "第三条")
        s.basics.preferHighlighted = true
        XCTAssertEqual(result(o, s).action?.label, "第二条")
        s.basics.preferredWords = ["第一条"]
        XCTAssertEqual(result(o, s).action?.label, "第一条")
        s.basics.pauseWords = ["第三条"]
        XCTAssertNil(result(o, s).action)
        s.basics.pauseWords = []
        s.basics.preferredWords = []
        for order in [ChoiceOrder.single, .keywords] {
            s.basics.choiceOrder = order
            XCTAssertNil(result(o, s).action)
        }
        s.basics.choiceOrder = .random
        o.highlightedOptions.append(o.options[0])
        XCTAssertNil(result(o, s).action)
        var unsafe = options(["购买补给", "去看看"])
        unsafe.highlightedOptions = [unsafe.options[1]]
        XCTAssertNil(result(unsafe, s).action)
    }

    func testGoldNeedsContrastingStrokesNotABrightBackground() throws {
        func sample(gold: Bool, solid: Bool) throws -> CGImage {
            let ctx = try XCTUnwrap(CGContext(data:nil,width:176,height:48,bitsPerComponent:8,bytesPerRow:0,
                space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue))
            ctx.setFillColor(gray:0.12, alpha:1)
            ctx.fill(CGRect(x:0,y:0,width:176,height:48))
            ctx.setFillColor(red:1,green:gold ? 0.77 : 1,blue:gold ? 0.14 : 1,alpha:1)
            if solid { ctx.fill(CGRect(x:0,y:0,width:176,height:48)) }
            else {
                for x in stride(from:8,to:168,by:12) { ctx.fill(CGRect(x:x,y:5,width:5,height:38)) }
            }
            return try XCTUnwrap(ctx.makeImage())
        }
        let roi = CGRect(x:0,y:0,width:1,height:1)
        XCTAssertTrue(CloudInteractions.highlighted(try sample(gold:true,solid:false),rect:roi))
        XCTAssertFalse(CloudInteractions.highlighted(try sample(gold:false,solid:false),rect:roi))
        XCTAssertFalse(CloudInteractions.highlighted(try sample(gold:true,solid:true),rect:roi))
    }

    func testAdvanceAndHangoutDelaysDoNotLeakIntoOtherModes() throws {
        var s = config
        s.basics.timing.dialogueMS = 500
        s.basics.timing.hangoutMS = 800
        s.tools.hangout = true
        s.tools.routeWords = ["第二条"]
        var story = Observation()
        story.hasDialogueAnchor = true
        story.dialogue = [label("等待这一句",0.85,x:0.5)]
        var p = SessionPolicy(settings:s,armed:true)
        let a = result(story,s)
        guard case .waiting = p.consider(a,stamp:try frame(1),now:1.9) else {return XCTFail()}
        XCTAssertEqual(p.consider(a,stamp:try frame(2),now:2.1),.tap(try XCTUnwrap(a.action)))
        var route = options()
        route.hangoutChoices = true
        let b = result(route,s)
        for t in [3.0,3.3,3.71] {
            if case .tap = p.consider(b,stamp:try frame(t),now:t+0.01) {XCTFail()}
        }
        XCTAssertEqual(p.consider(b,stamp:try frame(3.9),now:3.91),.tap(try XCTUnwrap(b.action)))
        XCTAssertEqual(TouchTiming.seconds(-500),0)
        XCTAssertEqual(TouchTiming.seconds(Int.max),5)
    }

    func testRandomDrawIsStableAcrossFreshObservations() throws {
        var s = config
        s.basics.choiceOrder = .random
        let o = options()
        let drawn = Set((0..<128).compactMap { n in
            Detector.choose(o, settings: s, layout: .standard, draw: UInt64(n)).action?.label
        })
        XCTAssertEqual(drawn, Set(o.options.map(\.text)))
        var policy = SessionPolicy(settings: s, armed: true)
        let pass = result(o, s)
        guard case .waiting = policy.consider(pass, stamp: try frame(1), now: 1.1),
              case .tap(let first) = policy.consider(pass, stamp: try frame(1.3), now: 1.4) else { return XCTFail() }
        _ = policy.consider(pass, stamp: try frame(2.7), now: 2.8)
        XCTAssertEqual(policy.consider(pass, stamp: try frame(3.1), now: 3.2), .tap(first))
    }

    func testDelayRequiresSameMenuAndNewCaptureAfterWait() throws {
        var s = config
        s.basics.timing.choiceMS = 500
        let first = result(options(), s)
        let next = result(options(["别的选项", "第二条", "第三条"]), s)
        var p = SessionPolicy(settings: s, armed: true)
        for (a,t,now) in [(first,1.0,1.01), (next,1.6,1.62), (next,1.9,2.24)] {
            if case .tap = p.consider(a, stamp: try frame(t), now: now) { XCTFail() }
        }
        XCTAssertEqual(p.consider(next, stamp: try frame(2.3), now: 2.4), .tap(try XCTUnwrap(next.action)))
        p.invalidateFrames()
        if case .tap = p.consider(next, stamp: try frame(6), now: 6.1) { XCTFail() }
    }

    func testPanelWaitStartsAtDeliveryAndZeroStillRequiresTwoListFrames() throws {
        var s = config
        s.basics.timing.waypointMS = 0
        s.basics.timing.panelMS = 500
        var list = Observation()
        list.page = .mapList
        let item = Label("七天神像-冰", 1, CGRect(x: 0.665,y: 0.55,width: 0.14,height: 0.025))
        list.mapChoices = [MapChoice(marker: "StatueOfTheSeven", label: item)]
        let first = result(list, s)
        let chosen = try XCTUnwrap(first.action)
        var p = SessionPolicy(settings: s, armed: true)
        if case .tap = p.consider(first, stamp: try frame(1), now: 1) { XCTFail() }
        XCTAssertEqual(p.consider(first, stamp: try frame(1.05), now: 1.1), .tap(chosen))
        p.delivered(chosen, at: 1.5)
        var detail = Observation()
        detail.page = .waypoint
        detail.verifiedMapPanel = true
        detail.verifiedWaypoint = true
        detail.controls = [label("传送", 0.92, x: 0.86)]
        let go = result(detail, s)
        guard case .waiting = p.consider(go, stamp: try frame(1.8), now: 2.1) else { return XCTFail() }
        XCTAssertEqual(p.consider(go, stamp: try frame(2.2), now: 2.3), .tap(try XCTUnwrap(go.action)))
    }

    func testCommissionNeedsReceiptAndDismissalToContinueToExpedition() throws {
        let s = config
        var o = Observation()
        o.hasDialogueAnchor = true
        o.guildMenu = true
        o.commissionEntry = label("领取「每日委托」奖励",0.31)
        o.guildEntry = label("探索派遣",0.47)
        let menu = result(o, s)
        let daily = try XCTUnwrap(menu.action)
        XCTAssertEqual(daily.kind, .daily)
        var reward = Observation()
        reward.page = .rewards
        reward.pageLabels = [label("获得物品",0.245,x:0.50)]
        reward.controls = [label("点击空白区域继续",0.9,x:0.50)]
        let popup = result(reward, s)
        let close = try XCTUnwrap(popup.action)
        var p = SessionPolicy(settings: s, armed: true)
        _ = p.consider(menu, stamp: try frame(1.0), now: 1.1)
        XCTAssertEqual(p.consider(menu, stamp: try frame(1.3), now: 1.4), .tap(daily))
        p.delivered(daily, at: 1.6)
        _ = p.consider(popup, stamp: try frame(2.5), now: 2.6)
        XCTAssertEqual(p.consider(popup, stamp: try frame(2.9), now: 3), .tap(close))
        var notDelivered = p
        p.delivered(close, at: 3.1)
        var interrupted = p
        interrupted.invalidateFrames()
        for t in [4.0, 4.3] {
            if case .tap = notDelivered.consider(menu, stamp: try frame(t), now:t) { XCTFail() }
            if case .tap = interrupted.consider(menu, stamp: try frame(t), now:t) { XCTFail() }
        }
        guard case .waiting = p.consider(menu, stamp: try frame(4), now: 4),
              case .tap(let entry) = p.consider(menu, stamp: try frame(4.3), now: 4.3) else { return XCTFail() }
        XCTAssertEqual(entry.kind, .openExpedition)
    }
}
