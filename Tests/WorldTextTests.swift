import XCTest
import CoreText
import CoreGraphics
@testable import TouchCore

final class WorldTextTests: XCTestCase {
    private var settings: Settings {
        var s = Settings()
        s.basics.chests = true
        return s
    }

    private func scene(_ word: String, icon: Bool = false, size: CGFloat = 34, face: String = "PingFangSC-Medium",
                       horizontalScale: CGFloat = 1) throws -> (CGImage, CGRect) {
        let w = 1440, h = 990
        let context = try XCTUnwrap(CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(red: 0.1, green: 0.16, blue: 0.22, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: w, height: h))
        let font = CTFontCreateWithName(face as CFString, size, nil)
        let row = CTLineCreateWithAttributedString(NSAttributedString(string: word, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1)
        ]))
        let rect = CTLineGetBoundsWithOptions(row, .useGlyphPathBounds)
        context.translateBy(x: 907, y: 495)
        if icon {
            context.setFillColor(gray: 1, alpha: 1)
            context.fillEllipse(in: CGRect(x: -48, y: -12, width: 24, height: 24))
        }
        context.scaleBy(x: horizontalScale, y: 1)
        context.textPosition = CGPoint(x: -rect.minX, y: -rect.midY)
        CTLineDraw(row, context)
        let box = CGRect(x: (907 - (icon ? 48.0 : 0)) / CGFloat(w), y: (495 - rect.height / 2) / CGFloat(h),
                         width: (rect.width * horizontalScale + (icon ? 48 : 0)) / CGFloat(w),
                         height: rect.height / CGFloat(h))
        return (try XCTUnwrap(context.makeImage()), box)
    }

    func testChestNeedsEveryPrintedCharacter() throws {
        for name in Layout.standard.chestNames {
            for (size, face, ratio) in [(CGFloat(34), "PingFangSC-Medium", CGFloat(1)),
                                        (29, "PingFangSC-Semibold", 1), (41, "PingFangSC-Medium", 0.68)] {
                let (image, rect) = try scene(name, size: size, face: face, horizontalScale: ratio)
                let inferred = String(name.prefix(2)) + "宝籍"
                let answer = try WorldText.refine([Label(inferred, 0.3, rect)], in: image,
                                                    settings: settings, layout: .standard)
                XCTAssertEqual(answer[0].text, name, "\(size) \(face) \(ratio)")
                XCTAssertGreaterThanOrEqual(answer[0].confidence, 0.5)
            }
        }
    }

    func testChestDoesNotCorrectLookalikesOrOverrideOtherRows() throws {
        for value in ["精致的宝籍", "精致宝簯", "精致宝稲", "开启宝箱", "华丽的宝箱", "精致的宝箱钥匙", "精致的宝", "精致的宝相"] {
            let (image, bounds) = try scene(value)
            let wrong = Label("精致宝籍", 0.3, bounds)
            XCTAssertEqual(try WorldText.refine([wrong], in: image, settings: settings, layout: .standard), [wrong], value)
        }
        let (image, bounds) = try scene("精致的宝箱")
        let low = Label("精致宝籍", 0.3, bounds)
        for raw in [[low, Label("领取", 0.50, bounds)], [Label("精致宝物柜", 0.8, bounds)], [Label("购买宝箱", 0.3, bounds)]] {
            XCTAssertEqual(try WorldText.refine(raw, in: image, settings: settings, layout: .standard), raw)
        }
        XCTAssertEqual(try WorldText.refine([low], in: image, settings: settings, layout: .standard,
                                             chestRows: [CGPoint(x: 0.6, y: 0.55)]), [low])
        XCTAssertEqual(try WorldText.refine([low], in: image, settings: Settings(), layout: .standard), [low])
        // The compatibility Vision model may be certain even when it has omitted 箱.
        let partial = CGRect(x:bounds.minX,y:bounds.minY,width:bounds.width * 0.80,height:bounds.height)
        let truncated = [Label("精致的宝", 1, partial)]
        XCTAssertEqual(try WorldText.refine(truncated, in: image, settings: settings,
                                           layout: .standard).first?.text, "精致的宝箱")
    }

    func testSeparationRequiresAGapAndExactSecondRead() throws {
        let (image, rect) = try scene("薄荷", icon: true)
        let input = [Label("•薄荷", 0.30, rect)]
        let checked = try WorldText.refine(input, in: image, settings: settings, layout: .standard)
        XCTAssertEqual(checked.first?.text, "薄荷")
        XCTAssertGreaterThan(try XCTUnwrap(checked.first).rect.minX, rect.minX)
        let (plain, a) = try scene("薄荷")
        let noGap = [Label("•薄荷", 0.30, a)]
        XCTAssertEqual(try WorldText.refine(noGap, in: plain, settings: settings, layout: .standard), noGap)
        let (other, b) = try scene("苹果", icon: true)
        let wrong = [Label("•薄荷", 0.30, b)]
        XCTAssertEqual(try WorldText.refine(wrong, in: other, settings: settings, layout: .standard), wrong)
        var s = settings
        s.basics.excludedItems = ["薄荷"]
        XCTAssertEqual(try WorldText.refine(input, in: image, settings: s, layout: .standard), input)
    }

    func testInvestigationRetryNeedsBothMatchingTextAndFeatureSwitch() throws {
        let (image, rect) = try scene("调查", icon:true)
        let row = [Label(",调查",1,rect)]
        var s = settings
        s.pickupEnabled = false
        XCTAssertEqual(try WorldText.refine(row,in:image,settings:s,layout:.standard),row)
        s.basics.investigate = true
        XCTAssertEqual(try WorldText.refine(row,in:image,settings:s,layout:.standard).first?.text,"调查")
        let extra = [Label(",调查机关",1,rect)]
        XCTAssertEqual(try WorldText.refine(extra,in:image,settings:s,layout:.standard),extra)
    }
}
