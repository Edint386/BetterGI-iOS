import Foundation
import XCTest
@testable import TouchCore

final class StorySafetyTests: XCTestCase {
    private let settings = Settings()
    private func stamp(_ t: Double) throws -> FrameStamp {
        let size = CGSize(width: 2853, height: 2007)
        return FrameStamp(target: Region.china.rawValue,
                          space: try TouchSpace(pixels: size, points: size, revision: 1),
                          generation: 1, capturedAt: t)
    }

    private func marked(_ kind: ActionKind, text: String = "点击后继续") -> Analysis {
        var obs = Observation()
        obs.hasDialogueAnchor = kind == .advance
        obs.hasIntertitle = kind == .intertitle
        let rect = CGRect(x: 0.46, y: 0.87, width: 0.08, height: 0.05)
        return Analysis(observation: obs, action: Suggestion(kind, label: text, point: rect.middle, rect: rect), reason: "")
    }

    func testIndependentOrdinaryAndIntertitleTiming() throws {
        XCTAssertEqual(Layout.standard.advanceCooldown, 0.2)
        XCTAssertEqual(Layout.standard.intertitleCooldown, 1.2)
        var policy = SessionPolicy(settings: settings, armed: true)
        var taps = [Double]()
        for (time, kind) in [(0.0, ActionKind.advance), (0.1, .advance), (0.21, .advance),
                             (0.42, .intertitle), (0.7, .advance), (1.5, .intertitle), (1.66, .intertitle)] {
            let observation = marked(kind, text: "第 \(time) 帧")
            if case .tap = policy.consider(observation, stamp: try stamp(time), now: time) { taps.append(time) }
        }
        XCTAssertEqual(taps, [0, 0.21, 0.42, 0.7, 1.66])
    }

    func testIntertitleBlockedWhenDisabledAndNeverSentInPreview() throws {
        for disabledStory in [true, false] {
            var s = settings
            if disabledStory { s.dialogueEnabled = false } else { s.basics.intertitles = false }
            var p = SessionPolicy(settings: s, armed: true)
            if case .tap = p.consider(marked(.intertitle), stamp: try stamp(1), now: 1.1) { XCTFail() }
        }
        var p = SessionPolicy(settings: settings, armed: false)
        let frame = marked(.intertitle)
        XCTAssertEqual(p.consider(frame, stamp: try stamp(0), now: 0.1), .preview(frame.action!))
    }

    func testLoadingAndOtherUIAreNotIntertitles() throws {
        let ctx = try XCTUnwrap(CGContext(data: nil, width: 569, height: 400, bitsPerComponent: 8,
                                          bytesPerRow: 569, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue))
        for tone in [0.0, 0.02, 0.30, 1.0] {
            ctx.setFillColor(gray: tone, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: 569, height: 400))
            for foreground in [false, true] {
                if foreground {
                    ctx.setFillColor(gray: 1, alpha: 1)
                    ctx.fill(CGRect(x: 180, y: 190, width: 205, height: 15))
                    ctx.fill(CGRect(x: 261, y: 37, width: 46, height: 12))
                }
                let image = try XCTUnwrap(ctx.makeImage())
                XCTAssertNil(Intertitle.standard.inspect(try GrayScreen(image)))
            }
        }
    }

    func testSecondOCRNeverIntroducesNewCommandOrMovesIt() {
        let first = Label("传送", 0.3, CGRect(x: 0.8, y: 0.86, width: 0.08, height: 0.06))
        let strong = Label("传送", 0.9, first.rect)
        let distant = Label("传送", 1, first.rect.offsetBy(dx: -0.1, dy: 0))
        let wrong = Label("购买", 1, first.rect)
        XCTAssertEqual(PageActions.confirmedControls([first], secondRead: [strong], threshold: 0.5), [strong])
        for scanned in [[distant], [wrong], [first], [strong, strong]] {
            XCTAssertEqual(PageActions.confirmedControls([first], secondRead: scanned, threshold: 0.5), [first])
        }
    }
}
