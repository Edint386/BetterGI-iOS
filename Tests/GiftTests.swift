import CoreGraphics
import XCTest
@testable import TouchCore

final class GiftTests: XCTestCase {
    private let size = CGSize(width: 1440,height:990)
    private func glyphs(_ locations: [Double] = [0.43,0.63]) throws -> CGImage {
        let ctx = try XCTUnwrap(CGContext(data:nil,width:1440,height:990,bitsPerComponent:8,bytesPerRow:1440,
                                    space:CGColorSpaceCreateDeviceGray(),bitmapInfo:CGImageAlphaInfo.none.rawValue))
        for y in locations {
            let a = CGPoint(x:1440*0.79,y:990*(1-y))
            ctx.setFillColor(gray:1,alpha:1)
            ctx.fill(CGRect(x:a.x-20,y:a.y-21,width:40,height:42))
            ctx.setFillColor(gray:0,alpha:1)
            ctx.fill(CGRect(x:a.x-19,y:a.y+2,width:38,height:7))
            ctx.fill(CGRect(x:a.x-4,y:a.y-21,width:7,height:40))
        }
        return try XCTUnwrap(ctx.makeImage())
    }

    private func word(_ name: String, _ x: Double, _ y: Double) -> Label {
        Label(name,0.92,CGRect(x:x-0.045,y:y-0.018,width:0.09,height:0.036))
    }

    private func settings(_ scene: CGImage) throws -> Settings {
        var s = Settings()
        s.tools.claimAll = true
        s.tools.claimGifts = true
        for page in ["活动奖励","成就"] {
            s.tools.save(try ControlMark(role:.claimGift,center:CGPoint(x:0.79,y:0.43),image:scene,item:page))
        }
        return s
    }

    private func stamp(_ time: Double) throws -> FrameStamp {
        FrameStamp(target:Region.china.rawValue,space:try TouchSpace(pixels:size,points:size,revision:1),
                   generation:1,capturedAt:time)
    }

    func testGiftMarksAreBoundToTheNamedPageAndLayout() throws {
        let image = try glyphs()
        var s = try settings(image)
        XCTAssertFalse(Settings().tools.claimGifts)
        XCTAssertTrue(s.giftReady(on:size))
        XCTAssertFalse(s.giftReady(on:CGSize(width:2500,height:1050)))
        s.tools.save(try ControlMark(role:.claimGift,center:CGPoint(x:0.79,y:0.43),image:image,item:"成就"))
        XCTAssertEqual(s.tools.learned.count,2)
        let restored = try JSONDecoder().decode(Settings.self,from:JSONEncoder().encode(s))
        XCTAssertEqual(restored.tools.learned.compactMap(\.boundPage),["活动奖励","成就"])
        let g = try GrayScreen(image)
        let names = [word("活动奖励",0.20,0.07)]
        func hits(_ labels: [Label]) -> [Label] {
            GiftLocation.find(in:g,words:labels,settings:s,context:ScanContext(),layout:.standard)
        }
        XCTAssertEqual(hits(names).count,2)
        XCTAssertTrue(hits([word("见闻",0.20,0.07)]).isEmpty)
        XCTAssertTrue(hits(names + [word("成就",0.40,0.03)]).isEmpty)
        XCTAssertEqual(hits(names + [word("已领取",0.4,0.43)]).count,1)
        s.tools.claimGifts = false
        XCTAssertTrue(hits(names).isEmpty)
    }

    func testSameGiftIsNotClickedAfterPopupOrInterruption() throws {
        let image = try glyphs()
        let s = try settings(image)
        let g = try GrayScreen(image)
        let labels = [word("活动奖励",0.15,0.06)]
        var p = SessionPolicy(settings:s,armed:true)
        var taps = [Int]()
        for t in [1.0,1.25,2.0,2.2,3.1,3.4,4.0,4.5,4.75,10.0,10.5] {
            let context = p.context(at:t)
            let matches = GiftLocation.find(in:g,words:labels,settings:s,context:context,layout:.standard)
            let a = try XCTUnwrap(DailyPanels.decide(labels,settings:s,context:context,gifts:matches))
            if case .tap(let v) = p.consider(a, stamp:try stamp(t),now:t+0.01) {
                XCTAssertEqual(v.kind,.claimGift)
                p.delivered(v,at:t+0.05)
                XCTAssertTrue(p.awaitingReward(at:t+0.10))
                taps.append(Int((v.point.y*100).rounded()))
                p.invalidateFrames()
            }
        }
        XCTAssertEqual(taps,[43,63])
    }

    func testIconNeverOverridesUnsafePageOrTextButton() throws {
        let image = try glyphs()
        let s = try settings(image)
        let labels = [word("活动奖励",0.15,0.06)]
        let icons = GiftLocation.find(in:try GrayScreen(image),words:labels,settings:s,context:ScanContext(),layout:.standard)
        for label in ["自选奖励","花费","领取条件","需购买","充值","兑换","是否确认","付费","选择奖励","解锁"] {
            XCTAssertNil(DailyPanels.decide(labels+[word(label,0.56,0.37)],settings:s,gifts:icons)?.action)
        }
        let all = DailyPanels.decide(labels+[word("全部领取",0.75,0.91)],settings:s,gifts:icons)
        XCTAssertEqual(all?.action?.kind,.rewardButton)
        var context = ScanContext()
        context.claimedGifts = (0..<30).map { GiftLocation(page:String($0),point:.zero) }
        XCTAssertTrue(GiftLocation.find(in:try GrayScreen(image),words:labels,settings:s,context:context,layout:.standard).isEmpty)
    }
}
