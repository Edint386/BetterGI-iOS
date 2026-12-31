import XCTest
@testable import TouchCore

final class ShortChoiceTests: XCTestCase {
    private var settings: Settings {
        var s = Settings()
        s.region = .chinaCloud
        s.pickupEnabled = false
        s.choiceEnabled = true
        return s
    }

    private let bubble = CGPoint(x: 0.643, y: 0.738)
    private func text(_ value: String, _ confidence: Double = 0.5, x: CGFloat = 0.66, y: CGFloat = 0.723) -> Label {
        Label(value, confidence, CGRect(x: x, y: y, width: 0.11, height: 0.033))
    }

    private func mark(_ a: [Label], _ b: [Label], config: Settings? = nil) -> Label? {
        InnerScreen.optionLabel(a, b, center: bubble, settings: config ?? settings, layout: .standard)
    }

    private func choice(_ label: Label, config: Settings? = nil) -> Analysis {
        var obs = Observation()
        obs.hasDialogueAnchor = true
        obs.options = [label]
        obs.markedOptions = obs.options
        return Detector.decide(obs, settings: config ?? settings)
    }

    private func stamp(_ time: Double) throws -> FrameStamp {
        let space = try TouchSpace(pixels: .init(width: 2853, height: 2007),
                                   points: .init(width: 951, height: 669), revision: 7)
        return FrameStamp(target: settings.region.rawValue, space: space, generation: 2, capturedAt: time)
    }

    func testPunctuationDriftConfirmsSameChoiceWithoutChangingOriginalText() throws {
        let a = choice(text("（转动花瓶。）"))
        let b = choice(text("(转动花瓶。"))
        var p = SessionPolicy(settings: settings, armed: true)
        guard case .waiting = p.consider(a, stamp: try stamp(0), now: 0.05) else { return XCTFail() }
        XCTAssertEqual(p.consider(b, stamp: try stamp(0.36), now: 0.39), .tap(try XCTUnwrap(b.action)))
        XCTAssertEqual(b.action?.label, "(转动花瓶。")
    }

    func testOnlySameRowMayBeRereadAndThresholdStillApplies() {
        let a = text("（转动花瓶。）", 0.30)
        let b = text("（转动花瓶。", 0.5)
        XCTAssertEqual(mark([a], [b]), b)
        XCTAssertNil(mark([a], []))
        XCTAssertNil(mark([a], [a]))
        XCTAssertNil(mark([a], [text("（转动花瓶。）", 1, y: 0.62)]))
        XCTAssertNil(mark([a], [text("（转动花瓶。）", 1, x: 0.77)]))
        XCTAssertNil(mark([a], [text("（转动其它花瓶。）", 1)]))
        XCTAssertNil(mark([a], [a,b]))
        XCTAssertNil(mark([a,b], [b]))
        XCTAssertNil(mark([text("()。")], []))
    }

    func testSplitClosingMarkRequiresAdjacentGlyphAndIdenticalFullReread() {
        let a = text("(转动花瓶。",1)
        let b = Label("）",0.5,CGRect(x:0.773,y:0.728,width:0.008,height:0.021))
        let full = text("（转动花瓶。）",1)
        XCTAssertEqual(mark([b,a],[full]),full)
        XCTAssertNil(mark([a,b],[]))
        XCTAssertNil(mark([a,b],[a]))
        XCTAssertNil(mark([a,b],[text("（转动花瓶。）",0.3)]))
        XCTAssertNil(mark([a,b],[text("（转动另一个花瓶。）",1)]))
        XCTAssertNil(mark([a,Label("）",1,b.rect.offsetBy(dx:0.03,dy:0))],[full]))
        XCTAssertNil(mark([a,Label("）",1,b.rect.offsetBy(dx:0,dy:0.03))],[full]))
        XCTAssertNil(mark([a,Label("1",1,b.rect)],[full]))
        var s = settings
        s.basics.pauseWords = ["花瓶"]
        XCTAssertNil(mark([a,b],[full],config:s))
    }

    func testRecheckKeepsTheFullRowUnlessParenthesesEncloseTheText() {
        let size = CGSize(width: 2853, height: 2007)
        let row = CGRect(x: 0.659, y: 0.716, width: 0.321, height: 0.044)
        let weak = text("（转动花瓶。）", 0.3)
        let retry = InnerScreen.retryRegion(row, label: weak, size: size)
        XCTAssertEqual(retry.minX, row.minX)
        XCTAssertEqual(retry.height, row.height)
        XCTAssertEqual((weak.rect.maxX - retry.maxX) * size.width,
                       weak.rect.height * size.height / 2, accuracy: 0.01)
        XCTAssertGreaterThan(retry.maxX, weak.rect.midX)
        for value in ["转动花瓶", "(转动花瓶。", "第2项)", "转动(1次)", "()"] {
            let other = InnerScreen.retryRegion(row, label: text(value, 0.3), size: size)
            XCTAssertEqual(other.width, row.width)
            XCTAssertEqual(other.midY, row.midY, accuracy: 0.0001)
            XCTAssertLessThan(other.height, row.height)
        }
    }

    func testRecheckNeverDropsDigitsOrTrailingActions() {
        let weak = text("(转动2次。)", 0.3)
        XCTAssertNotNil(mark([weak], [text("(转动2次。")]))
        XCTAssertNil(mark([weak], [text("(转动1次。")]))
        XCTAssertNil(mark([weak], [text("(转动2")]))
        XCTAssertNil(mark([text("(继续并消耗原石。)", 0.3)], [text("(继续")]))
        var s = settings
        s.basics.pauseWords = ["次。)"]
        XCTAssertNil(mark([weak], [text("(转动2次。")], config: s))
    }

    func testChoiceNeedsNewFramesAfterAnExpiredFrameOrDisplayChange() throws {
        let a = choice(text("（转动花瓶。）"))
        let b = choice(text("(转动花瓶。"))
        var p = SessionPolicy(settings: settings, armed: true)
        guard case .waiting = p.consider(a, stamp: try stamp(0), now: 0.05) else { return XCTFail() }
        guard case .waiting = p.consider(b, stamp: try stamp(0.1), now: 1.5) else { return XCTFail() }
        guard case .waiting = p.consider(a, stamp: try stamp(1.6), now: 1.65) else { return XCTFail() }
        p.invalidateFrames()
        guard case .waiting = p.consider(b, stamp: try stamp(1.8), now: 1.85) else { return XCTFail() }
        XCTAssertEqual(p.consider(a, stamp: try stamp(2.1), now: 2.2), .tap(try XCTUnwrap(a.action)))
    }

    func testChoiceAfterDialogueUsesNormalGapButTwoChoicesStillWait() throws {
        var obs = Observation()
        obs.hasDialogueAnchor = true
        obs.dialogue = [text("说完这一句", 1, x: 0.36, y: 0.83)]
        let advance = Detector.decide(obs, settings: settings)
        let a = choice(text("(转动花瓶。)"))
        let b = choice(text("拿起碎片"))
        var p = SessionPolicy(settings: settings, armed: true)
        XCTAssertEqual(p.consider(advance, stamp: try stamp(0), now: 0.02), .tap(try XCTUnwrap(advance.action)))
        _ = p.consider(a, stamp: try stamp(0.25), now: 0.27)
        XCTAssertEqual(p.consider(a, stamp: try stamp(0.6), now: 0.62), .tap(try XCTUnwrap(a.action)))
        _ = p.consider(b, stamp: try stamp(0.8), now: 0.85)
        if case .tap = p.consider(b, stamp: try stamp(1.3), now: 1.33) { XCTFail("连续选项过早触发") }
        XCTAssertEqual(p.consider(b, stamp: try stamp(2.25), now: 2.28), .tap(try XCTUnwrap(b.action)))
    }

    func testDifferentWordsCannotShareTheConfirmation() throws {
        var p = SessionPolicy(settings: settings, armed: true)
        for (i, line) in ["向左转动。","向右转动。","向右转动两次。","离开"].enumerated() {
            let t = Double(i) / 2
            if case .tap = p.consider(choice(text(line)), stamp: try stamp(t), now: t) { XCTFail() }
        }
    }

    func testRereadingCannotBypassSensitiveTermsOrUserChoiceRules() {
        var s = settings
        let a = text("（转动花瓶。）", 0.3)
        let b = text("（转动花瓶。")
        s.basics.pauseWords = ["花瓶"]
        XCTAssertNil(mark([a], [b], config: s))
        XCTAssertNil(choice(b, config: s).action)
        XCTAssertNil(mark([text("确认购买", 0.3)], [text("确认购买", 1)]))
        XCTAssertNil(choice(text("（确认购买。）", 1)).action)
        s.basics.pauseWords = []
        s.basics.choiceOrder = .keywords
        s.basics.preferredWords = ["等待"]
        XCTAssertNil(choice(b, config: s).action)
        s.choiceEnabled = false
        XCTAssertNil(choice(b, config: s).action)
    }
}
