import CoreGraphics
import XCTest
@testable import TouchCore

final class FishingTests: XCTestCase {
    private let dim = CGSize(width: 1440,height:990)
    private func cue(_ word: String, x: Double = 0.5, y: Double = 0.25, score: Double = 1) -> Label {
        Label(word, score, CGRect(x:x-0.05,y:y-0.015,width:0.10,height:0.03))
    }

    private func setup() throws -> (Settings, Analysis) {
        let ctx = try XCTUnwrap(CGContext(data:nil,width:1440,height:990,bitsPerComponent:8,bytesPerRow:1440,
                                        space:CGColorSpaceCreateDeviceGray(),bitmapInfo:CGImageAlphaInfo.none.rawValue))
        var s = Settings()
        s.pickupEnabled = false
        s.dialogueEnabled = false
        s.tools.autoHook = true
        let points: [(ControlRole,CGPoint)] = [(.fishingHUD,CGPoint(x:0.08,y:0.08)),(.liftRod,CGPoint(x:0.86,y:0.83))]
        var buttons = [Label]()
        for (role,point) in points {
            ctx.setFillColor(gray:1,alpha:1)
            ctx.fillEllipse(in: CGRect(x:point.x*1440-11,y:(1-point.y)*990-11,width:22,height:22))
            let image = try XCTUnwrap(ctx.makeImage())
            let mark = try ControlMark(role:role,center:point,image:image)
            s.tools.save(mark)
            let g = try GrayScreen(image)
            buttons.append(try XCTUnwrap(mark.match(g,item:"")))
        }
        var o = Observation()
        o.pageLabels = [buttons[0],cue("鱼儿上钩了！")]
        o.controls = [buttons[1]]
        return (s,Analysis.task(o,.liftRod,buttons[1],"test"))
    }

    private func frame(_ t: Double) throws -> FrameStamp {
        FrameStamp(target: Region.china.rawValue,space:try TouchSpace(pixels:dim,points:dim,revision:1),
                   generation:1,capturedAt:t)
    }

    func testFishingNeedsBothMarksAndSameScreen() throws {
        var (s, _) = try setup()
        XCTAssertTrue(s.active(armed:true,screen:dim).hasActions)
        XCTAssertFalse(s.active(armed:true,screen:CGSize(width:2500,height:1170)).hasActions)
        s.tools.learned.removeFirst()
        XCTAssertFalse(s.active(armed:true,screen:dim).hasActions)
        XCTAssertFalse(Settings().tools.autoHook)
    }

    func testOnlyOneCenteredBiteNoticeCounts() {
        for ok in ["鱼儿上钩了！","上钩啦","有鱼上钩了","鱼儿上钩啦"] {
            XCTAssertNotNil(Fishing.bite([cue(ok)], layout:.standard))
        }
        for bad in [[cue("上钩概率")],[cue("上钩了",x:0.85)],[cue("上钩了",y:0.72)],
                    [cue("鱼儿上钩了",score:0.3)],[cue("鱼儿上钩了"),cue("确认",x:0.38)],
                    [cue("鱼儿上钩了"),cue("上钩了",y:0.16)],[cue("还没上钩")]] {
            XCTAssertNil(Fishing.bite(bad, layout:.standard))
        }
    }

    func testOneBiteCannotFireTwiceEvenAfterInterruption() throws {
        let (s, ready) = try setup()
        var p = SessionPolicy(settings:s,armed:true)
        let empty = Analysis(observation:Observation(),action:nil,reason:"")
        var o = Observation()
        o.fishingIdle = true
        let idle = Analysis(observation:o,action:nil,reason:"")
        guard case .waiting = p.consider(ready,stamp:try frame(1),now:1.1),
              case .tap(let action) = p.consider(ready,stamp:try frame(1.3),now:1.4) else {return XCTFail()}
        p.delivered(action,at:1.6)
        _ = p.consider(idle,stamp:try frame(6.0),now:6.0)
        p.invalidateFrames()
        _ = p.consider(idle,stamp:try frame(6.1),now:6.1)
        _ = p.consider(empty,stamp:try frame(6.4),now:6.4)
        for t in [6.9,7.1,12,12.4] {
            guard case .waiting = p.consider(ready,stamp:try frame(t),now:t) else {return XCTFail()}
        }
        _ = p.consider(idle,stamp:try frame(13),now:13)
        _ = p.consider(idle,stamp:try frame(13.3),now:13.3)
        _ = p.consider(ready,stamp:try frame(14),now:14.1)
        _ = p.consider(ready,stamp:try frame(14.1),now:15.1)
        guard case .waiting = p.consider(ready,stamp:try frame(15.3),now:15.4) else {return XCTFail()}
        XCTAssertEqual(p.consider(ready,stamp:try frame(15.6),now:15.7),.tap(action))
    }

    func testConflictingWorldOrDialogueCannotRaiseHook() throws {
        let (s, ready) = try setup()
        let action = try XCTUnwrap(ready.action)
        var obs = ready.observation
        obs.hasWorldAnchor = true
        XCTAssertFalse(Fishing.verified(action,obs,settings:s,layout:.standard))
        obs.hasWorldAnchor = false
        obs.hasDialogueAnchor = true
        XCTAssertFalse(Fishing.verified(action,obs,settings:s,layout:.standard))
        obs.hasDialogueAnchor = false
        obs.controls = [cue("提竿")]
        XCTAssertFalse(Fishing.verified(action,obs,settings:s,layout:.standard))
    }
}
