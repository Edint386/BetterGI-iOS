import XCTest
@testable import TouchCore

final class CloudFieldTests: XCTestCase {
    let inner = CGSize(width: 2853, height: 2007)
    let outer = CGSize(width: 2034, height: 1398)
    let phone = CGSize(width: 2556, height: 1179)

    private var cloud: Settings {
        var s = Settings()
        s.region = .chinaCloud
        s.basics.chests = true
        s.basics.investigate = true
        s.basics.teleport = true
        return s
    }

    private func anchor(for size: CGSize, x: CGFloat = 0.04) throws -> Anchor {
        let json = #"{"role":"world","patch":[0.04,0.05],"aspect":\#(size.width / size.height),"center":[\#(x),0.05]}"#
        return try JSONDecoder().decode(Anchor.self, from: Data(json.utf8))
    }

    private func mark(_ name: String, _ y: CGFloat = 0.5) -> Label {
        Label(name, 1, CGRect(x: 0.66, y: y - 0.014, width: 0.10, height: 0.028))
    }

    private func world(_ s: Settings, _ names: [String]) -> Analysis {
        var o = Observation()
        o.hasWorldAnchor = true
        o.items = names.enumerated().map { mark($0.element, 0.46 + 0.07 * CGFloat($0.offset)) }
        return Detector.decide(o, settings: s)
    }

    private func stamp(_ t: Double, revision: UInt64 = 1) throws -> FrameStamp {
        FrameStamp(target: Region.chinaCloud.rawValue,
                   space: try TouchSpace(pixels: inner, points: inner, revision: revision),
                   generation: 1, capturedAt: t)
    }

    func testPresetsMatchClientAndPanelIndependentlyOfDialogue() {
        var s = cloud
        s.dialogueEnabled = false
        s.innerScreenPreset = false
        for size in [inner, outer, CGSize(width: 1398, height: 2034)] {
            let active = s.active(armed: true, screen: size)
            XCTAssertTrue(active.pickupEnabled && active.basics.chests && active.basics.investigate)
        }
        for size in [phone, .zero] {
            XCTAssertFalse(s.active(armed: true, screen: size).needsWorld)
        }
        for region in [Region.china, .globalCloud, .global] {
            s.region = region
            XCTAssertFalse(s.active(armed: true, screen: outer).needsWorld)
        }
        s.region = .chinaCloud
        s.useCloudWorld = false
        XCTAssertFalse(s.active(armed: true, screen: inner).needsWorld)
        XCTAssertTrue(s.active(armed: false, screen: inner).needsWorld)
    }

    func testHandMarkedPanelsSurviveUpdatesAndClearIndividually() throws {
        var s = cloud
        s.anchors[.world] = try anchor(for: inner)
        XCTAssertFalse(s.usesPreset(.world, for: inner))
        XCTAssertTrue(s.usesPreset(.world, for: outer))
        s.saveAnchor(try anchor(for: outer, x: 0.05))
        s.saveAnchor(try anchor(for: inner, x: 0.07))
        s = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(s.manualAnchor(.world, for: outer)?.center.x, 0.05)
        XCTAssertEqual(s.manualAnchor(.world, for: inner)?.center.x, 0.07)
        XCTAssertNil(s.manualAnchor(.world, for: phone))
        s.removeAnchor(.world, for: inner)
        XCTAssertTrue(s.usesPreset(.world, for: inner))
        XCTAssertEqual(s.manualAnchor(.world, for: outer)?.center.x, 0.05)
        s.clearAnchors()
        XCTAssertTrue(s.anchors.isEmpty)
        XCTAssertNil(s.manualAnchor(.world, for: outer))
    }

    func testDefaultCatalogAndCustomListUpgrade() throws {
        var old = cloud
        let original = old.allowedItems
        XCTAssertEqual(Settings.betterGIDrops.count, 676)
        XCTAssertEqual(old.pickupNames.count, 678)
        XCTAssertTrue(old.pickupNames.contains("流放者之杯"))
        XCTAssertTrue(old.pickupNames.contains("精锻用良矿"))
        for name in ["拾取", "调查", "观景点", "购买", "普通的宝箱"] {
            XCTAssertFalse(old.pickupNames.contains(name))
        }
        old.allowedItems = ["薄荷"]
        let bytes = try JSONEncoder().encode(old)
        var upgraded = try JSONDecoder().decode(Settings.self, from: bytes)
        upgraded.resolvePickupDefaults()
        XCTAssertFalse(upgraded.useBetterGIDrops)
        XCTAssertEqual(upgraded.pickupNames, ["薄荷"])
        upgraded.useBetterGIDrops = true
        XCTAssertEqual(upgraded.allowedItems, ["薄荷"])
        XCTAssertTrue(upgraded.pickupNames.contains("精锻用良矿"))
        upgraded.useBetterGIDrops = false
        XCTAssertEqual(upgraded.pickupNames, ["薄荷"])
        XCTAssertEqual(cloud.allowedItems, original)
    }

    func testPickupOrderAndBlacklistAreAppliedBeforeTapping() {
        var s = cloud
        let loot = ["流放者之杯", "精锻用良矿"]
        XCTAssertEqual(world(s, loot).action?.label, loot.first)
        s.basics.excludedItems = [loot[0]]
        XCTAssertEqual(world(s, loot).action?.label, loot.last)
        s.basics.excludedItems = loot
        XCTAssertNil(world(s, loot).action)
        s.basics.chests = false
        s.allowedItems.append("普通的宝箱")
        XCTAssertEqual(world(s, ["普通的宝箱", "调查"]).action?.kind, .investigate)
        s.basics.investigate = false
        XCTAssertNil(world(s, ["普通的宝箱", "调查", "调查机关"]).action)
    }

    func testMapRowsAreSortedAfterExcludingMarkersAndTasks() {
        let statue = MapChoice(marker: "StatueOfTheSeven", label: mark("七天神像-冰", 0.67))
        let domain = MapChoice(marker: "Domain", label: mark("秘境", 0.51))
        let markRow = MapChoice(marker: "Domain", label: mark("标记", 0.40))
        let unknown = MapChoice(marker: "Quest", label: mark("望向入梦的白冕", 0.41))
        var o = Observation()
        o.page = .mapList
        o.mapChoices = [statue, unknown, markRow, domain]
        XCTAssertEqual(Detector.decide(o, settings: cloud).action?.label, "秘境")
        o.mapChoices = [unknown, markRow, statue]
        XCTAssertEqual(Detector.decide(o, settings: cloud).action?.label, "七天神像-冰")
        var s = cloud
        s.basics.selectTeleportPoint = false
        XCTAssertNil(Detector.decide(o, settings: s).action)
        s = cloud
        s.basics.teleport = false
        XCTAssertNil(Detector.decide(o, settings: s).action)
        o.mapChoices = [unknown, markRow]
        XCTAssertNil(Detector.decide(o, settings: cloud).action)
        o.mapChoices = [statue, statue]
        XCTAssertNil(Detector.decide(o, settings: cloud).action)
        XCTAssertEqual(Set(CloudMap.symbols.map(\.name)).count, 26)
    }

    func testPauseCannotReuseTargetOrClaimAndChangesApply() throws {
        var s = cloud
        var p = SessionPolicy(settings: s, armed: true)
        let a = world(s, ["普通的宝箱", "调查"])
        guard case .waiting = p.consider(a, stamp: try stamp(0), now: 0.05) else { return XCTFail() }
        p.delivered(Suggestion(.mail, label: "全部领取", point: .zero, rect: .zero), at: 0.07)
        XCTAssertTrue(p.awaitingReward(at: 0.1))
        s.basics.chests = false
        p.apply(s)
        XCTAssertFalse(p.awaitingReward(at: 0.15))
        let b = world(s, ["普通的宝箱", "调查"])
        guard case .waiting = p.consider(b, stamp: try stamp(0.3), now: 0.4) else { return XCTFail() }
        p.invalidateFrames()
        guard case .waiting = p.consider(b, stamp: try stamp(600), now: 600.1) else { return XCTFail() }
        XCTAssertEqual(p.consider(b, stamp: try stamp(600.4), now: 600.5), .tap(try XCTUnwrap(b.action)))
        p.apply(s)
        _ = p.consider(b, stamp: try stamp(602), now: 602)
        if case .tap = p.consider(b, stamp: try stamp(603), now: 603) { XCTFail("编辑设置不能重复发送同一目标") }
    }

    func testControlCenterAndLongAbsenceNeedTwoFreshFrames() throws {
        for code in ["target_interrupted", "no_picture", "landscape_required", "capture_panel_changed"] {
            var recovery = DisplayRecovery()
            XCTAssertEqual(recovery.accept(try stamp(0), orientation: 4, now: 0), .ready)
            guard case .waiting = recovery.interrupt(code, now: 0.3) else { return XCTFail() }
            XCTAssertNil(recovery.expired(at: 3600))
            XCTAssertNotEqual(recovery.accept(try stamp(1), orientation: 4, now: 3600), .ready)
            XCTAssertNotEqual(recovery.accept(try stamp(3600.1), orientation: 4, now: 3600.2), .ready)
            XCTAssertEqual(recovery.accept(try stamp(3600.6), orientation: 4, now: 3600.7), .ready)
        }
    }

    func testMapChoiceDelayAndFreshConfirmation() throws {
        var p = SessionPolicy(settings: cloud, armed: true)
        var list = Observation()
        list.page = .mapList
        list.mapChoices = [MapChoice(marker: "StatueOfTheSeven", label: mark("七天神像-冰", 0.67))]
        let a = Detector.decide(list, settings: cloud)
        for t in [0.0, 0.1] {
            guard case .waiting = p.consider(a, stamp: try stamp(t), now: t) else { return XCTFail() }
        }
        XCTAssertEqual(p.consider(a, stamp: try stamp(0.22), now: 0.22), .tap(try XCTUnwrap(a.action)))
        var panel = Observation()
        panel.page = .waypoint
        panel.pageLabels = [mark("七天神像-冰", 0.05)]
        panel.controls = [mark("传送", 0.93)]
        let b = Detector.decide(panel, settings: cloud)
        for t in [0.23, 0.25] {
            guard case .waiting = p.consider(b, stamp: try stamp(t), now: t) else { return XCTFail() }
        }
        XCTAssertEqual(p.consider(b, stamp: try stamp(0.31), now: 0.31), .tap(try XCTUnwrap(b.action)))
    }
}
