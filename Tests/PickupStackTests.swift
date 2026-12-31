import CoreGraphics
import XCTest

@testable import TouchCore

final class PickupStackTests: XCTestCase {
    private var settings: Settings {
        var s = Settings()
        s.region = .chinaCloud
        s.dialogueEnabled = false
        s.tools.lootMode = .batch
        return s
    }

    private func screenshot(extra: CGFloat? = nil) throws -> GrayScreen {
        let ctx = try XCTUnwrap(
            CGContext(
                data: nil, width: 569, height: 400, bitsPerComponent: 8, bytesPerRow: 569,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        ctx.setFillColor(gray: 0.10, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: 569, height: 400))
        if let extra {
            ctx.setFillColor(gray: 0.93, alpha: 1)
            ctx.fill(CGRect(x: 333, y: 400 - (extra * 400).rounded() - 11, width: 65, height: 22))
        }
        return try GrayScreen(XCTUnwrap(ctx.makeImage()))
    }

    private func row(_ y: CGFloat, _ name: String = "薄荷") -> Label {
        Label(name, 0.94, CGRect(x: 0.622, y: y - 0.015, width: 0.090, height: 0.030))
    }

    private func observation(_ n: Int = 2) -> Observation {
        var obs = Observation()
        obs.hasWorldAnchor = true
        obs.items = (0..<n).map { i in
            row(0.5 + (CGFloat(i) - CGFloat(n - 1) / 2) * 0.068, i % 2 == 0 ? "薄荷" : "甜甜花")
        }
        obs.verifiedWorldRows = obs.items
        return obs
    }

    private func analyze(_ input: Observation, _ s: Settings, policy: SessionPolicy? = nil, at time: Double = 0) throws
        -> Analysis
    {
        var o = input
        if policy?.context(at: time).triedPickupAll != true {
            o.pickupStack = PickupStack.detect(o, gray: try screenshot())
        }
        return Detector.decide(o, settings: s)
    }

    private func stamp(_ t: Double, source: Region = .chinaCloud, wide: Bool = false) throws -> FrameStamp {
        let size = wide ? CGSize(width: 2556, height: 1179) : CGSize(width: 2853, height: 2007)
        let space = try TouchSpace(pixels: size, points: size, revision: 1)
        return FrameStamp(target: source.rawValue, space: space, generation: 2, capturedAt: t)
    }

    func testHeightFollowsTopRowForTwoThroughSixDrops() throws {
        for count in 2...6 {
            var s = settings
            var o = observation(count)
            let first = try XCTUnwrap(o.items.first)
            o.items.reverse()
            var previous = first.rect.minY
            for h in PickupHeight.allCases {
                s.tools.pickupHeight = h
                let a = try XCTUnwrap(analyze(o, s).action)
                XCTAssertEqual(a.kind, .pickupAll)
                XCTAssertLessThan(a.rect.maxY, previous)
                XCTAssertEqual(a.point.x, first.rect.midX, accuracy: 0.001)
                XCTAssertEqual(a.point.y, first.rect.midY - 0.068 * h.fraction, accuracy: 0.001)
                XCTAssertGreaterThan(a.point.y, 0.24)
                previous = a.point.y
            }
        }
    }

    func testOneDropMixedListAndExclusionsKeepIndividualRules() throws {
        var s = settings
        XCTAssertEqual(try analyze(observation(1), s).action?.kind, .pickup)
        var mixed = observation()
        mixed.items[1] = row(0.534, "调查")
        mixed.verifiedWorldRows = mixed.items
        XCTAssertEqual(try analyze(mixed, s).action?.kind, .pickup)
        mixed.items[1] = row(0.534, "普通的宝箱")
        mixed.verifiedWorldRows = mixed.items
        s.basics.chests = true
        XCTAssertEqual(try analyze(mixed, s).action?.kind, .pickup)
        mixed = observation()
        mixed.interactionIconVisible = true
        XCTAssertNil(PickupStack.detect(mixed, gray: try screenshot()))
        s.basics.excludedItems = ["薄荷"]
        let remaining = try XCTUnwrap(analyze(observation(), s).action)
        XCTAssertEqual(remaining.kind, .pickup)
        XCTAssertEqual(remaining.label, "甜甜花")
        s.basics.excludedItems = ["甜甜花", "薄荷"]
        XCTAssertNil(try analyze(observation(), s).action)
        s.basics.excludedItems = ["苹果"]
        XCTAssertEqual(try analyze(observation(), s).action?.kind, .pickup)
        s.basics.excludedItems = []
        s.pickupEnabled = false
        XCTAssertNil(try analyze(observation(), s).action)
        s.pickupEnabled = true
        for mode in [LootMode.allow, .exclude, .quick] {
            s.tools.lootMode = mode
            XCTAssertEqual(try analyze(observation(), s).action?.kind, .pickup)
        }
    }

    func testUnrecognizedOrDisallowedRowCancelsGroupTap() throws {
        let s = settings
        for word in ["领取", "进入", "晶核", "购买", "确认", "派遣", "调查点"] {
            var o = observation()
            o.items[1] = row(0.534, word)
            o.verifiedWorldRows = o.items
            o.visibleDrops = o.items
            let a = try analyze(o, s)
            XCTAssertEqual(a.action?.kind, .pickup, word)
            XCTAssertEqual(a.action?.label, "薄荷", word)
        }
        var o = observation()
        o.verifiedWorldRows.removeLast()
        XCTAssertNil(PickupStack.detect(o, gray: try screenshot()))
        o = observation()
        o.items[1] = Label("甜甜花", 0.3, o.items[1].rect)
        o.verifiedWorldRows = o.items
        XCTAssertEqual(try analyze(o, s).action?.kind, .pickup)
    }

    func testRejectsGapsUncenteredListsAndNeighbors() throws {
        let g = try screenshot()
        for ys: [CGFloat] in [
            [0.432, 0.568], [0.398, 0.466], [0.534, 0.602], [0.432, 0.477, 0.568],
            [0.465, 0.466, 0.534], [0.5, 0.5],
        ] {
            var o = observation()
            o.items = ys.map { row($0) }
            o.verifiedWorldRows = o.items
            XCTAssertNil(PickupStack.detect(o, gray: g))
        }
        for extra: CGFloat in [0.398, 0.602] {
            XCTAssertNil(PickupStack.detect(observation(), gray: try screenshot(extra: extra)))
        }
        XCTAssertNil(PickupStack.detect(observation(7), gray: g))
    }

    func testSlowReadOfPreRefreshFrameDoesNotTriggerFallback() throws {
        let s = settings
        var policy = SessionPolicy(settings: s, armed: true)
        let list = observation()
        let first = try analyze(list, s)
        let all = try XCTUnwrap(first.action)
        XCTAssertEqual(policy.consider(first, stamp: try stamp(0), now: 0.04), .tap(all))
        policy.delivered(all, at: 0.10)
        XCTAssertEqual(policy.pickupRefreshDelay(at: 0.10), 0.45, accuracy: 0.0001)
        XCTAssertEqual(policy.pickupRefreshDelay(at: 0.40), 0.15, accuracy: 0.0001)
        XCTAssertEqual(policy.pickupRefreshDelay(at: 0.56), 0)
        let early = try analyze(list, s, policy: policy, at: 0.16)
        XCTAssertEqual(policy.consider(early, stamp: try stamp(0.16), now: 0.89), .waiting("等待全拾取结果"))
        let fresh = try analyze(list, s, policy: policy, at: 1.05)
        let action = try XCTUnwrap(fresh.action)
        XCTAssertEqual(action.kind, .pickup)
        XCTAssertEqual(policy.consider(fresh, stamp: try stamp(1.05), now: 1.08), .tap(action))
    }

    func testOneAttemptThenFallbackUntilTwoEmptyFrames() throws {
        let s = settings
        var policy = SessionPolicy(settings: s, armed: true)
        let list = observation()
        let first = try analyze(list, s)
        let all = try XCTUnwrap(first.action)
        XCTAssertEqual(policy.consider(first, stamp: try stamp(0), now: 0.03), .tap(all))
        policy.delivered(all, at: 0.07)
        XCTAssertTrue(policy.context(at: 0.1).triedPickupAll)
        let fallback = try analyze(list, s, policy: policy, at: 0.2)
        let single = try XCTUnwrap(fallback.action)
        XCTAssertEqual(single.kind, .pickup)
        guard case .waiting = policy.consider(fallback, stamp: try stamp(0.22), now: 0.23) else { return XCTFail() }
        XCTAssertEqual(policy.consider(fallback, stamp: try stamp(0.7), now: 0.73), .tap(single))
        policy.delivered(single, at: 0.74)
        let empty = try analyze(observation(0), s)
        _ = policy.consider(empty, stamp: try stamp(0.86), now: 0.88)
        policy.invalidateFrames()
        _ = policy.consider(empty, stamp: try stamp(1.01), now: 1.05)
        XCTAssertTrue(policy.context(at: 1.07).triedPickupAll)
        _ = policy.consider(empty, stamp: try stamp(1.28), now: 1.30)
        XCTAssertFalse(policy.context(at: 1.31).triedPickupAll)
        XCTAssertEqual(policy.consider(first, stamp: try stamp(1.52), now: 1.55), .tap(all))
    }

    func testColoredListNeedsTwoFreshFramesAndCannotLeakToOtherLayouts() throws {
        let s = settings
        var o = observation()
        o.verifiedWorldRows = []
        o.immediateLoot = o.items
        let analysis = try analyze(o, s)
        let a = try XCTUnwrap(analysis.action)
        var policy = SessionPolicy(settings: s, armed: true)
        guard case .waiting = policy.consider(analysis, stamp: try stamp(0), now: 0.03) else { return XCTFail() }
        guard case .waiting = policy.consider(analysis, stamp: try stamp(0.22), now: 2.2) else { return XCTFail() }
        guard case .waiting = policy.consider(analysis, stamp: try stamp(2.3), now: 2.35) else { return XCTFail() }
        XCTAssertEqual(policy.consider(analysis, stamp: try stamp(2.6), now: 2.63), .tap(a))
        var other = SessionPolicy(settings: s, armed: true)
        for t in [0.0, 0.2, 0.4] {
            guard case .waiting = other.consider(analysis, stamp: try stamp(t, wide: true), now: t + 0.04) else {
                return XCTFail()
            }
        }
        var preview = SessionPolicy(settings: s, armed: false)
        _ = preview.consider(analysis, stamp: try stamp(0), now: 0.04)
        XCTAssertEqual(preview.consider(analysis, stamp: try stamp(0.24), now: 0.27), .preview(a))
        preview.delivered(a, at: 0.30)
        XCTAssertFalse(preview.context(at: 0.4).triedPickupAll)
    }

    func testOlderDailyPreferencesKeepModeAndNewHeightCanBeSaved() throws {
        var old = settings
        old.tools.lootMode = .quick
        old.tools.food = "松茸"
        let encoded = try JSONEncoder().encode(old)
        XCTAssertFalse(String(decoding: encoded, as: UTF8.self).contains("batchHeight"))
        var saved = try JSONDecoder().decode(Settings.self, from: encoded)
        XCTAssertEqual(saved.tools.pickupHeight, .normal)
        XCTAssertEqual(saved.tools.lootMode, .quick)
        XCTAssertEqual(saved.tools.food, "松茸")
        saved.tools.lootMode = .batch
        saved.tools.pickupHeight = .high
        let back = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(saved))
        XCTAssertEqual(back.tools.lootMode, .batch)
        XCTAssertEqual(back.tools.pickupHeight, .high)
    }
}
