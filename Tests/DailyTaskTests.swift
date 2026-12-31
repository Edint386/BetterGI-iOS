import XCTest

@testable import TouchCore

final class DailyTaskTests: XCTestCase {
    func testQuickRecoveryNeedsOnePlausibleNumberAndAMatchingRedBar() {
        let normal = label("1800 / 16000", 0.5, 0.934)
        XCTAssertEqual(DailyUI.healthReading([normal], bar: 0.11), "1800/16000")
        XCTAssertNil(DailyUI.healthReading([normal], bar: 0.29))
        XCTAssertNil(DailyUI.healthReading([normal, normal], bar: 0.11))
        for text in ["0/16000", "6300/16000", "1800", "18/16", "1800/16000/1", "1800/16000%"] {
            XCTAssertNil(DailyUI.healthReading([label(text, 0.50, 0.934)], bar: 0.11))
        }
        XCTAssertNil(DailyUI.healthReading([label("1800/16000", 0.5, 0.915)], bar: 0.11))
        XCTAssertNil(DailyUI.healthReading([label("1800/16000", 0.5, 0.934, 0.30)], bar: 0.11))
    }

    func testRecoveryRespectsSharedFoodTimestampAndManualLayouts() {
        var s = base
        s.tools.lowHealth = true
        s.tools.recoverySeconds = 30
        var p = SessionPolicy(settings: s, armed: true, lastFoodTime: 0)
        XCTAssertFalse(p.context(at: 29).recoveryReady)
        XCTAssertTrue(p.context(at: 31).recoveryReady)
        let button = label("回血", 0.325, 0.92)
        let action = Suggestion(.recovery, label: button.text, point: button.rect.middle, rect: button.rect)
        p.delivered(action, at: 32)
        p.invalidateFrames()
        XCTAssertFalse(p.context(at: 36).recoveryReady)
        XCTAssertFalse(p.context(at: 36).foodReady)
        XCTAssertFalse(s.active(armed: true, screen: CGSize(width: 1920, height: 1080)).tools.lowHealth)
    }

    private var base: Settings {
        var settings = Settings()
        settings.region = .chinaCloud
        return settings
    }
    private let size = CGSize(width: 2853, height: 2007)
    private func label(_ name: String, _ x: CGFloat = 0.14, _ y: CGFloat = 0.065, _ confidence: Double = 0.95) -> Label
    {
        Label(name, confidence, CGRect(x: x - 0.043, y: y - 0.016, width: 0.086, height: 0.032))
    }
    private func stamp(_ t: Double, epoch: UInt64 = 1) throws -> FrameStamp {
        let space = try TouchSpace(pixels: size, points: size, revision: 1)
        return FrameStamp(target: Region.chinaCloud.rawValue, space: space, generation: epoch, capturedAt: t)
    }
    private func next(
        _ s: Settings, _ rows: [Label], _ p: inout SessionPolicy, _ at: Double,
        _ expected: ActionKind, file: StaticString = #filePath, line: UInt = #line
    ) throws {
        let obs = try XCTUnwrap(
            DailyPanels.decide(rows, settings: s, context: p.context(at: at)), file: file, line: line)
        let action = try XCTUnwrap(obs.action, obs.reason, file: file, line: line)
        XCTAssertEqual(action.kind, expected, file: file, line: line)
        guard case .waiting = p.consider(obs, stamp: try stamp(at), now: at + 0.01) else {
            XCTFail("Expected a second frame", file: file, line: line)
            return
        }
        let decided = p.consider(obs, stamp: try stamp(at + 0.28), now: at + 0.29)
        XCTAssertEqual(decided, .tap(action), file: file, line: line)
        if case .tap = decided { p.delivered(action, at: at + 0.34) }
    }

    func testLegacySettingsKeepOriginalDefaultsAndAllowIndependentUpdates() throws {
        let old = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(base))
        XCTAssertEqual(old.tools.lootMode, .allow)
        XCTAssertTrue(old.tools.names.isEmpty)
        var s = old
        s.tools.dailyReward = true
        s.tools.members = ["班尼特"]
        s.tools.expeditionHours = 12
        s.tools.waitForSpeech = true
        s.tools.lootMode = .quick
        let saved = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(saved.tools.members, ["班尼特"])
        XCTAssertEqual(saved.tools.expeditionHours, 12)
        XCTAssertTrue(saved.tools.dailyReward && saved.tools.waitForSpeech)
        XCTAssertEqual(saved.tools.lootMode, .quick)
        XCTAssertEqual(saved.allowedItems, old.allowedItems)
        XCTAssertEqual(saved.active(armed: true, screen: CGSize(width: 1920, height: 1080)).tools.lootMode, .allow)
    }

    func testDailyDoesNotEnableOtherPagesOrRedispatch() throws {
        var s = base
        s.tools.dailyReward = true
        s.basics.dismissRewards = true
        var guild = Observation()
        guild.guildMenu = true
        guild.hasDialogueAnchor = true
        guild.commissionEntry = label("领取「每日委托」奖励", 0.72, 0.32)
        let action = try XCTUnwrap(Detector.decide(guild, settings: s).action)
        XCTAssertEqual(action.kind, .daily)
        var p = SessionPolicy(settings: s, armed: true)
        p.delivered(action, at: 0.4)
        XCTAssertTrue(p.awaitingReward(at: 1))
        var mail = Observation()
        mail.page = .mail
        mail.pageLabels = [label("邮件")]
        mail.controls = [label("全部领取", 0.15, 0.90)]
        XCTAssertNil(Detector.decide(mail, settings: s).action)
        var reward = Observation()
        reward.page = .rewards
        reward.pageLabels = [label("获得物品", 0.5, 0.23)]
        reward.controls = [label("点击空白处继续", 0.5, 0.91)]
        XCTAssertEqual(Detector.decide(reward, settings: s).action?.kind, .dismissReward)
        reward.controls = [label("再次派遣", 0.69, 0.92)]
        XCTAssertNil(Detector.decide(reward, settings: s).action)
        XCTAssertFalse(p.awaitingReward(at: 12.4))
    }

    func testDailyAndExpeditionPriorityAndPauseWords() {
        var s = base
        s.tools.dailyReward = true
        s.basics.expeditions = true
        var o = Observation()
        o.guildMenu = true
        o.hasDialogueAnchor = true
        o.guildEntry = label("探索派遣", 0.7, 0.47)
        o.commissionEntry = label("领取「每日委托」奖励", 0.7, 0.3)
        XCTAssertEqual(Detector.decide(o, settings: s).action?.kind, .daily)
        s.basics.pauseWords = ["委托"]
        XCTAssertNil(Detector.decide(o, settings: s).action)
        s.basics.pauseWords = []
        o.commissionEntry = label("领取「冒险等阶」奖励", 0.7, 0.3)
        XCTAssertNil(Detector.decide(o, settings: s).action)
        o.commissionEntry = nil
        XCTAssertEqual(Detector.decide(o, settings: s).action?.kind, .openExpedition)
    }

    func testSlowVisionFrameCannotConsumeOrEraseAConfirmedDailyReceipt() throws {
        var s = base
        s.tools.dailyReward = true
        s.basics.dismissRewards = true
        var p = SessionPolicy(settings: s, armed: true)
        var scene = Observation()
        scene.hasDialogueAnchor = true
        scene.guildMenu = true
        scene.commissionEntry = label("领取「每日委托」奖励", 0.75, 0.32)
        let menu = Detector.decide(scene, settings: s)
        _ = p.consider(menu, stamp: try stamp(0), now: 0.1)
        let start = try XCTUnwrap(menu.action)
        XCTAssertEqual(p.consider(menu, stamp: try stamp(0.3), now: 0.38), .tap(start))
        p.delivered(start, at: 0.45)
        var reward = Observation()
        reward.page = .rewards
        reward.pageLabels = [label("获得物品", 0.5, 0.24)]
        reward.controls = [label("点击空白处关闭", 0.5, 0.9)]
        let result = Detector.decide(reward, settings: s)
        guard case .waiting = p.consider(result, stamp: try stamp(0.6), now: 6.2) else { return XCTFail() }
        guard case .waiting = p.consider(result, stamp: try stamp(6.25), now: 6.3) else { return XCTFail() }
        XCTAssertTrue(p.awaitingReward(at: 6.3))
        XCTAssertEqual(p.consider(result, stamp: try stamp(6.55), now: 6.6), .tap(try XCTUnwrap(result.action)))
        p.invalidateFrames()
        XCTAssertFalse(p.awaitingReward(at: 6.7))
    }

    func testExcludeModeRequiresAnItemRowAndExclusionsAlwaysWin() {
        var s = base
        s.allowedItems = []
        s.useBetterGIDrops = false
        var o = Observation()
        o.hasWorldAnchor = true
        o.items = [label("测试矿石", 0.67, 0.50)]
        o.visibleDrops = o.items
        XCTAssertNil(Detector.decide(o, settings: s).action)
        s.tools.lootMode = .exclude
        XCTAssertEqual(Detector.decide(o, settings: s).action?.kind, .pickup)
        o.visibleDrops = []
        XCTAssertNil(Detector.decide(o, settings: s).action)
        o.visibleDrops = o.items
        s.basics.excludedItems = ["测试矿石"]
        XCTAssertNil(Detector.decide(o, settings: s).action)
        for name in ["购买物品", "开启挑战", "派遣", "商店", "提交", "普通的宝箱", "调查机关", "冒险家协会"] {
            o.items = [label(name, 0.67, 0.50)]
            o.visibleDrops = o.items
            XCTAssertNil(Detector.decide(o, settings: s).action, name)
        }
        s.tools.lootMode = .quick
        o.items = [label("彩色掉落", 0.67, 0.5)]
        o.visibleDrops = []
        o.immediateLoot = o.items
        XCTAssertNil(Detector.decide(o, settings: s).action)
        s.basics.excludedItems = []
        XCTAssertEqual(Detector.decide(o, settings: s).action?.kind, .pickup)
    }

    func testUpstreamBlacklistAndPersonalExceptionPrecedence() {
        XCTAssertEqual(Settings.betterGIDeny.count,4901)
        var s = base
        var obs = Observation()
        obs.hasWorldAnchor = true
        obs.items = [label("螃蟹",0.68,0.5)]
        obs.visibleDrops = obs.items
        // A cross-listed item is legal in whitelist mode but not in blacklist mode.
        s.allowedItems = ["螃蟹"]
        XCTAssertEqual(Detector.decide(obs,settings:s).action?.kind,.pickup)
        s.tools.lootMode = .exclude
        XCTAssertNil(Detector.decide(obs,settings:s).action)
        s.tools.personalOverrides = true
        XCTAssertEqual(Detector.decide(obs,settings:s).action?.kind,.pickup)
        s.basics.excludedItems = ["螃蟹"]
        XCTAssertNil(Detector.decide(obs,settings:s).action)
        s.tools.lootMode = .quick
        XCTAssertNil(Detector.decide(obs,settings:s).action)
        // Explicit exceptions cannot authorize payments or an NPC conversation.
        for word in ["购买", "确认", "对话","使用树脂"] {
            s.allowedItems = [word]
            obs.items = [label(word,0.66,0.5)]
            obs.visibleDrops = obs.items
            XCTAssertNil(Detector.decide(obs,settings:s).action)
        }
    }

    func testFuzzyRulesAreConstrainedByBothNamesAndRealDropProof() {
        XCTAssertEqual(Settings.betterGIFuzzy.count,27)
        for (pattern,name) in Settings.betterGIFuzzy {
            XCTAssertTrue(Settings.betterGIDrops.contains(name),name)
            XCTAssertEqual(pattern.count,name.count)
            XCTAssertTrue(pattern.contains("〇"))
            XCTAssertTrue(zip(pattern,name).allSatisfy { $0 == "〇" || $0 == $1 })
        }
        var s = base
        s.useBetterGIDrops = false
        s.allowedItems = ["夏槲果"]
        var o = Observation()
        o.hasWorldAnchor = true
        o.items = [label("夏木果",0.67,0.52)]
        o.visibleDrops = o.items
        XCTAssertNil(Detector.decide(o,settings:s).action)
        s.tools.fuzzyLoot = true
        XCTAssertEqual(Detector.decide(o,settings:s).action?.label,"夏槲果")
        for word in ["夏木果","夏槲果"] {
            s.basics.excludedItems = [word]
            XCTAssertNil(Detector.decide(o,settings:s).action)
        }
        s.basics.excludedItems = []
        o.visibleDrops = []
        XCTAssertNil(Detector.decide(o,settings:s).action)
        for word in ["夏果","夏树木果","夏木花","夏木果子"] {
            XCTAssertNil(Settings.fuzzyDrop(word,allowed:s.pickupNames))
        }
    }

    func testExtraInteractionUsesAnExactOptedInName() {
        var s = base
        s.tools.extraInteractions = true
        s.tools.interactions = ["挖掘", "调查点", "查看", "购买", "兑换", "开启挑战", "调查"]
        var o = Observation()
        o.hasWorldAnchor = true
        for name in ["挖掘", "调查点", "查看"] {
            o.items = [label(name, 0.66, 0.47)]
            XCTAssertEqual(Detector.decide(o, settings: s).action?.kind, .interact)
        }
        for name in ["挖掘机关", "调查", "开启挑战", "购买", "兑换", "查看公告"] {
            o.items = [label(name, 0.66, 0.47)]
            XCTAssertNil(Detector.decide(o, settings: s).action)
        }
        o.items = [label("挖掘", 0.66, 0.47)]
        o.hasWorldAnchor = false
        XCTAssertNil(Detector.decide(o, settings: s).action)
    }

    func testHangoutRoutesNeverFallBackToAnArbitraryOption() throws {
        XCTAssertEqual(DailyOptions.optionRoutes.count, 19)
        XCTAssertEqual(DailyOptions.optionRoutes.values.map(\.count).reduce(0, +), 102)
        var s = base
        s.tools.hangout = true
        s.tools.actor = "琳妮特"
        s.tools.ending = "结局2:大成功！"
        let key = try XCTUnwrap(s.tools.selectedWords.first)
        var o = Observation()
        o.hasDialogueAnchor = true
        o.options = [label(key, 0.76, 0.35), label("不匹配", 0.76, 0.51)]
        o.markedOptions = o.options
        XCTAssertEqual(Detector.decide(o, settings: s).action?.label, key)
        s.basics.pauseWords = [key]
        XCTAssertNil(Detector.decide(o, settings: s).action)
        s.basics.pauseWords = []
        s.tools.routeWords = ["匹配"]
        XCTAssertNil(Detector.decide(o, settings: s).action)
        s.tools.actor = "未选择"
        s.tools.routeWords = []
        s.choiceEnabled = true
        XCTAssertNil(Detector.decide(o, settings: s).action)
        s.tools.routeWords = [key]
        o.options.append(label("提交物品", 0.76, 0.65))
        o.markedOptions = o.options
        XCTAssertNil(Detector.decide(o, settings: s).action)
    }

    func testGenericClaimRequiresTitleAndFreeUnambiguousControls() throws {
        var s = base
        let standard = [label("活动奖励"), label("领取", 0.77, 0.45)]
        XCTAssertNil(DailyPanels.decide(standard, settings: s)?.action)
        s.tools.claimAll = true
        var p = SessionPolicy(settings: s, armed: true)
        try next(s, standard, &p, 0, .rewardButton)
        XCTAssertTrue(p.awaitingReward(at: 1))
        for word in ["购买", "自选宝箱", "原石兑换", "开通", "领取条件", "确认", "删除"] {
            XCTAssertNil(DailyPanels.decide(standard + [label(word, 0.55, 0.25)], settings: s)?.action, word)
        }
        XCTAssertNil(DailyPanels.decide([label("活动商店"), label("领取", 0.8, 0.5)], settings: s)?.action)
        XCTAssertNil(DailyPanels.decide(standard + [label("领取", 0.93, 0.45)], settings: s)?.action)
        let all = DailyPanels.decide(standard + [label("全部领取", 0.74, 0.89)], settings: s)
        XCTAssertEqual(all?.action?.label, "全部领取")
    }

    func testDeliveryRequiresThreeLinkedStepsAndOneItem() throws {
        var s = base
        s.tools.turnIn = true
        s.tools.turnInItems = ["薄荷"]
        let pick = [label("交付物品"), label("薄荷", 0.50, 0.36), label("0/1", 0.50, 0.51)]
        let put = [label("选择物品"), label("薄荷", 0.50, 0.36), label("数量1", 0.50, 0.55), label("放入", 0.65, 0.84)]
        let send = [label("交付物品"), label("薄荷", 0.50, 0.36), label("1/1", 0.52, 0.51), label("交付", 0.66, 0.88)]
        var p = SessionPolicy(settings: s, armed: true)
        XCTAssertNil(DailyPanels.decide(send, settings: s)?.action)
        XCTAssertNil(DailyPanels.decide(put, settings: s)?.action)
        try next(s, pick, &p, 0, .selectMaterial)
        try next(s, put, &p, 1, .placeMaterial)
        let context = p.context(at: 2)
        for danger in ["2/2", "选择数量", "稀有物品", "重置购买", "使用原石"] {
            XCTAssertNil(DailyPanels.decide(send + [label(danger, 0.3, 0.3)], settings: s, context: context)?.action)
        }
        var empty = send
        empty[2] = label("0/1", 0.52, 0.51)
        XCTAssertNil(DailyPanels.decide(empty, settings: s, context: context)?.action)
        let replay = try XCTUnwrap(DailyPanels.decide(send, settings: s, context: context))
        var slow = p
        guard case .waiting = slow.consider(replay, stamp: try stamp(2), now: 4.6) else { return XCTFail() }
        guard case .waiting = slow.consider(replay, stamp: try stamp(4.8), now: 4.9) else { return XCTFail() }
        XCTAssertEqual(slow.consider(replay, stamp: try stamp(5.2), now: 5.3), .tap(try XCTUnwrap(replay.action)))
        XCTAssertNil(DailyPanels.decide(send, settings: s, context: p.context(at: 18))?.action)
        var interrupted = p
        interrupted.invalidateFrames()
        for time in [2.1, 2.4] {
            guard case .waiting = interrupted.consider(replay, stamp: try stamp(time), now: time + 0.02) else {
                return XCTFail()
            }
        }
        try next(s, send, &p, 2, .submitMaterial)
        XCTAssertFalse(p.awaitingReward(at: 3))
        var preview = SessionPolicy(settings: s, armed: false)
        preview.delivered(try XCTUnwrap(replay.action), at: 3)
        XCTAssertNil(preview.context(at: 4).preceding)
    }

    func testCustomDispatchMatchesDurationAndRespectsBusyRoles() throws {
        var s = base
        s.basics.expeditions = true
        s.basics.redispatch = true
        s.tools.customExpedition = true
        s.tools.members = ["菲谢尔", "班尼特"]
        s.tools.expeditionHours = 12
        XCTAssertFalse(s.permitsRepeatExpedition)
        var p = SessionPolicy(settings: s, armed: true)
        let panel = [label("探索派遣"), label("4小时", 0.32, 0.47), label("12小时", 0.67, 0.47), label("选择角色", 0.71, 0.85)]
        let roles = [label("角色选择"), label("菲谢尔", 0.26, 0.38), label("派遣中", 0.55, 0.38), label("班尼特", 0.26, 0.59)]
        XCTAssertNil(DailyPanels.decide(roles, settings: s)?.action)
        try next(s, panel, &p, 0, .duration)
        try next(s, panel, &p, 1, .expeditionSlot)
        try next(s, roles, &p, 2, .member)
        XCTAssertEqual(p.context(at: 3).subject, "班尼特")
        let confirm = [label("探索派遣"), label("班尼特", 0.66, 0.35), label("12小时", 0.58, 0.45), label("派遣", 0.71, 0.90)]
        var wrong = confirm
        wrong[1] = label("菲谢尔", 0.66, 0.35)
        XCTAssertNil(DailyPanels.decide(wrong, settings: s, context: p.context(at: 3))?.action)
        wrong[1] = confirm[1]
        wrong[2] = label("20小时", 0.54, 0.45)
        XCTAssertNil(DailyPanels.decide(wrong, settings: s, context: p.context(at: 3))?.action)
        try next(s, confirm, &p, 3, .sendExpedition)
    }

    func testSelectedFoodAndPerRunInterval() throws {
        var s = base
        s.tools.autoFood = true
        s.tools.food = "甜甜花酿鸡"
        s.tools.foodMinutes = 5
        var p = SessionPolicy(settings: s, armed: true)
        let rows = [label("食物"), label("甜甜花酿鸡", 0.70, 0.30), label("使用", 0.73, 0.88)]
        XCTAssertNil(
            DailyPanels.decide([label("食物"), label("未知物品", 0.70, 0.30), label("使用", 0.73, 0.88)], settings: s)?.action)
        for text in ["复苏", "饱腹", "选择角色", "选择数量", "使用数量", "批量", "确认", "确定", "×5", "购买"] {
            XCTAssertNil(DailyPanels.decide(rows + [label(text, 0.33, 0.72)], settings: s)?.action, text)
        }
        try next(s, rows, &p, 0, .useFood)
        XCTAssertFalse(p.context(at: 180).foodReady)
        p.invalidateFrames()
        XCTAssertNil(DailyPanels.decide(rows, settings: s, context: p.context(at: 290))?.action)
        XCTAssertTrue(p.context(at: 302).foodReady)
        let restarted = SessionPolicy(settings: s, armed: true, lastFoodTime: 40)
        XCTAssertFalse(restarted.context(at: 339).foodReady)
        XCTAssertTrue(restarted.context(at: 340).foodReady)
    }

    func testMultipleFoodHeadingsAndLowConfidenceControl() {
        var s = base
        s.tools.autoFood = true
        s.tools.food = "甜甜花酿鸡"
        let headings = [label("背包"), label("食物", 0.31, 0.06), label("甜甜花酿鸡", 0.74, 0.36)]
        let weak = headings + [label("使用", 0.81, 0.92, 0.30)]
        XCTAssertNil(DailyPanels.decide(weak, settings: s)?.action)
        let valid = headings + [label("使用", 0.81, 0.92)]
        XCTAssertEqual(DailyPanels.decide(valid, settings: s)?.action?.kind, .useFood)
        XCTAssertNil(DailyPanels.decide(valid + [label("使用食物", 0.45, 0.10)], settings: s)?.action)
        XCTAssertNil(DailyPanels.decide(valid + [label("购买", 0.36, 0.5, 0.14)], settings: s)?.action)
    }

    func testPopupRequiresRecentDialogueAndTitle() throws {
        var s = base
        s.tools.closePages = true
        let rows = [label("教程"), label("点击空白处关闭", 0.5, 0.89)]
        XCTAssertNil(DailyPanels.decide(rows, settings: s)?.action)
        var p = SessionPolicy(settings: s, armed: true)
        var scene = Observation()
        scene.hasDialogueAnchor = true
        _ = p.consider(Detector.decide(scene, settings: s), stamp: try stamp(0), now: 0.05)
        XCTAssertNil(
            DailyPanels.decide(rows + [label("确认", 0.52, 0.75)], settings: s, context: p.context(at: 1))?.action)
        try next(s, rows, &p, 1, .closePage)
        XCTAssertFalse(p.context(at: 13).recentDialogue)
    }

    func testMailRequiresMatchingMenuAndSession() throws {
        var s = base
        s.basics.mail = true
        s.tools.openMail = true
        let page = [label("冒险等阶", 0.34, 0.12), label("生日", 0.37, 0.22), label("邮件", 0.094, 0.73)]
        var p = SessionPolicy(settings: s, armed: true)
        XCTAssertNil(DailyPanels.decide(page, settings: s)?.action)
        p.delivered(Suggestion(.openMenu, label: "派蒙", point: .zero, rect: .zero), at: 0)
        try next(s, page, &p, 1, .openMail)
        XCTAssertNil(DailyPanels.decide(page, settings: s, context: p.context(at: 3))?.action)
    }

    func testSpeechGateRejectsStaleResultsAndWaitsForSilence() throws {
        let gate = SpeechGate()
        XCTAssertEqual(gate.state(at: 0), .unavailable)
        gate.arm(at: 0)
        let id = try XCTUnwrap(gate.generation(at: 0.1))
        gate.observe(voice: true, at: 0.2, generation: id)
        gate.observe(voice: false, at: 0.6, generation: id)
        XCTAssertEqual(gate.state(at: 0.65), .speaking)
        gate.observe(voice: false, at: 1, generation: id)
        XCTAssertEqual(gate.state(at: 1.1), .quiet)
        gate.disarm()
        gate.arm(at: 1.2)
        gate.observe(voice: false, at: 1.22, generation: id)
        XCTAssertEqual(gate.state(at: 1.3), .unavailable)
        var s = base
        s.tools.waitForSpeech = true
        var obs = Observation()
        obs.hasDialogueAnchor = true
        obs.dialogue = [label("剧情第一句", 0.5, 0.87)]
        let scene = Detector.decide(obs, settings: s)
        var p = SessionPolicy(settings: s, armed: true)
        guard case .waiting = p.consider(scene, stamp: try stamp(2), now: 2.01, speech: .speaking)
        else { return XCTFail() }
        XCTAssertEqual(
            p.consider(scene, stamp: try stamp(2.2), now: 2.21, speech: .quiet), .tap(try XCTUnwrap(scene.action)))
    }

    func testCookingNeedsStableBandAndWhiteNeedle() {
        var clock = CookHistory()
        func band(_ value: Int, _ pointer: Bool = false) -> CookSample {
            CookSample(count: value, pointer: pointer, region: CGRect(x: 0.45, y: 0.65, width: 0.1, height: 0.03))
        }
        XCTAssertFalse(clock.triggered(band(200), time: 0))
        XCTAssertFalse(clock.triggered(band(201), time: 0.2))
        XCTAssertFalse(clock.triggered(band(158), time: 0.4))
        clock.reset()
        XCTAssertFalse(clock.triggered(band(200), time: 0.6))
        XCTAssertFalse(clock.triggered(band(201), time: 0.8))
        XCTAssertTrue(clock.triggered(band(171, true), time: 1))
        XCTAssertFalse(clock.triggered(band(170, true), time: 1.3))
        XCTAssertFalse(clock.triggered(band(140, true), time: 10))
    }

    func testSkillClockRejectsUnstableDigitsAndRecognizesTwoTimers() {
        let a = SkillReading.parse([label("7.3", 0.73, 0.89), label("88", 0.12, 0.91)])
        XCTAssertNil(a.skill)  // deliberately too wide
        let sample = SkillReading.parse([
            Label("7.3", 0.9, CGRect(x: 0.713, y: 0.88, width: 0.038, height: 0.023)),
            Label("12", 0.95, CGRect(x: 0.627, y: 0.90, width: 0.034, height: 0.026)),
        ])
        XCTAssertEqual(sample.skill, 7.3)
        XCTAssertEqual(sample.burst, 12)
        var clock = SkillClock()
        clock.read(sample, at: 1)
        XCTAssertNil(clock.skillEnd)
        clock.read(SkillReading(skill: 6.5, burst: 11.2), at: 1.8)
        XCTAssertEqual(clock.skillEnd, 8.3)
        XCTAssertEqual(clock.burstEnd, 13)
        clock.read(SkillReading(skill: 35, burst: nil), at: 2.5)
        XCTAssertNil(clock.skillEnd)
        XCTAssertNil(clock.burstEnd)
        clock.clear()
    }
}
