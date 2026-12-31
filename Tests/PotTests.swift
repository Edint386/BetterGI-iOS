import CoreGraphics
import XCTest
@testable import TouchCore

final class PotTests: XCTestCase {
    private var enabled: Settings {
        var s = Settings()
        s.region = .chinaCloud
        s.dialogueEnabled = false
        s.pickupEnabled = false
        s.tools.pot = .enter
        s.tools.placePot = true
        return s
    }
    private func mark(_ word: String, _ x: Double, _ y: Double, confidence: Double = 0.8) -> Label {
        Label(word, confidence, CGRect(x:x-0.05,y:y-0.016,width:0.10,height:0.032))
    }
    private func prompt(_ name: String = "进入「尘歌壶」") -> Observation {
        var o = Observation()
        o.hasWorldAnchor = true
        o.potRow = mark(name,0.696,0.50)
        return o
    }
    private func stamp(_ t: Double) throws -> FrameStamp {
        let dim = CGSize(width:2034,height:1398)
        return FrameStamp(target: Region.chinaCloud.rawValue,
                          space:try TouchSpace(pixels:dim,points:dim,revision:1),generation:1,capturedAt:t)
    }
    private var bag: [Label] {
        [mark("背包",0.10,0.082),mark("尘歌壶",0.76,0.27),mark("放置",0.84,0.91)]
    }

    func testUpgradeAndUnsupportedClientsDoNotActivatePot() throws {
        var s = Settings()
        s.dialogueEnabled = false
        s.pickupEnabled = false
        let old = try JSONDecoder().decode(Settings.self, from:JSONEncoder().encode(s))
        XCTAssertEqual(old.tools.pot, .off)
        XCTAssertFalse(old.hasActions)
        let saved = try JSONDecoder().decode(Settings.self,from: JSONEncoder().encode(enabled))
        XCTAssertTrue(saved.placesPot)
        XCTAssertTrue(saved.hasActions)
        let wide = saved.active(armed:true,screen:CGSize(width:2400,height:1080))
        XCTAssertEqual(wide.tools.pot,.off)
        XCTAssertFalse(wide.hasActions)
        var local = saved
        local.region = .china
        XCTAssertFalse(local.active(armed:true,screen:CGSize(width:2034,height:1398)).hasActions)
    }

    func testOnlyChosenDirectionAndCompleteTextCanTravel() {
        let s = enabled
        for text in ["进入尘歌壶","进入「尘歌壶」","进入『尘歌壶』"] {
            XCTAssertEqual(SereniteaPot.travel(prompt(text), settings:s, layout:.standard)?.action?.kind,.potTravel)
        }
        for text in ["进入","离开尘歌壶","申请进入尘歌壶","进入尘歌壶活动","进入好友的尘歌壶","进入「尘歌壶"] {
            XCTAssertNil(SereniteaPot.travel(prompt(text),settings:s,layout:.standard))
        }
        var leave = enabled
        leave.tools.pot = .leave
        XCTAssertNotNil(SereniteaPot.travel(prompt("离开尘歌壶"),settings:leave,layout:.standard))
        leave.basics.pauseWords = ["尘歌壶"]
        XCTAssertNil(SereniteaPot.travel(prompt("离开尘歌壶"),settings:leave,layout:.standard))
        var mixed = prompt()
        mixed.items = [mark("薄荷",0.67,0.59)]
        XCTAssertNil(SereniteaPot.travel(mixed, settings:s, layout:.standard))
    }

    func testPlacementNeedsBagHistoryAndCorrectItem() {
        let s = enabled
        var ctx = ScanContext()
        XCTAssertNil(DailyPanels.decide(bag, settings:s, context:ctx)?.action)
        ctx.preceding = .openPotBag
        ctx.potBagTried = true
        XCTAssertEqual(DailyPanels.decide(bag, settings:s, context:ctx)?.action?.kind,.placePot)
        var wrong = bag
        wrong[1] = mark("捕风瓶",0.76,0.27)
        XCTAssertNil(DailyPanels.decide(wrong,settings:s,context:ctx)?.action)
        for other in [mark("确认",0.5,0.9),mark("购买",0.5,0.3,confidence:0.1),mark("放置",0.70,0.88),
                      mark("尘歌壶",0.87,0.32),mark("邀请",0.22,0.25)] {
            XCTAssertNil(DailyPanels.decide(bag + [other],settings:s,context:ctx)?.action,other.text)
        }
        let heading = [bag[0]]
        let icons: [ControlRole: Label] = [.gadgets:mark("道具",0.53,0.06),.potItem:mark("图标",0.32,0.47)]
        XCTAssertEqual(DailyPanels.decide(heading,settings:s,context:ctx,icons:icons)?.action?.kind,.gadgetsTab)
        ctx.preceding = .gadgetsTab
        XCTAssertEqual(DailyPanels.decide(heading,settings:s,context:ctx,icons:icons)?.action?.kind,.selectPot)
        ctx.preceding = .selectPot
        XCTAssertNil(DailyPanels.decide(heading,settings:s,context:ctx,icons:icons)?.action)
    }

    func testFirstFramePreviewAndStaleHistoryAreNotReceipts() throws {
        let s = enabled
        var world = Observation()
        world.hasWorldAnchor = true
        let open = Analysis.task(world,.openPotBag,mark("背包",0.905,0.045),"test",identity:"尘歌壶")
        let action = try XCTUnwrap(open.action)
        var preview = SessionPolicy(settings:s, armed:false)
        preview.delivered(action,at:1)
        XCTAssertFalse(preview.context(at:2).potBagTried)
        var p = SessionPolicy(settings:s, armed:true)
        guard case .waiting = p.consider(open, stamp:try stamp(1),now:1) else {return XCTFail()}
        XCTAssertEqual(p.consider(open,stamp:try stamp(1.5),now:1.5),.tap(action))
        p.delivered(action,at:1.6)
        XCTAssertEqual(DailyPanels.decide(bag,settings:s,context:p.context(at:2))?.action?.kind,.placePot)
        XCTAssertNil(DailyPanels.decide(bag,settings:s,context:p.context(at:20))?.action)
        p.invalidateFrames()
        XCTAssertTrue(p.context(at:2).potBagTried)
        XCTAssertNil(DailyPanels.decide(bag,settings:s,context:p.context(at:2))?.action)
    }

    func testTravelDoesNotRearmOnPauseOrMenuChange() throws {
        let s = enabled
        let signal = try XCTUnwrap(SereniteaPot.travel(prompt(),settings:s,layout:.standard))
        var p = SessionPolicy(settings:s,armed:true)
        guard case .waiting = p.consider(signal,stamp:try stamp(1),now:1) else { return XCTFail() }
        guard case .tap(let sent) = p.consider(signal,stamp:try stamp(1.3),now:1.3) else { return XCTFail() }
        p.delivered(sent,at:1.35)
        p.invalidateFrames()
        var another = s
        another.tools.pot = .leave
        p.apply(another)
        let opposite = try XCTUnwrap(SereniteaPot.travel(prompt("离开尘歌壶"),settings:another,layout:.standard))
        for t in [12.0,12.4,14,14.4] {
            if case .tap = p.consider(opposite, stamp:try stamp(t),now:t) { XCTFail() }
        }
    }
}
