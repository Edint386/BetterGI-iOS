import Foundation
import CoreGraphics

public struct FrameStamp: Equatable, Sendable {
    public let target: String
    public let space: TouchSpace
    public let generation: UInt64
    public let capturedAt: TimeInterval

    public init(target: String, space: TouchSpace, generation: UInt64, capturedAt: TimeInterval) {
        self.target = target
        self.space = space
        self.generation = generation
        self.capturedAt = capturedAt
    }

    public func stillValid(bundle: String?, current: TouchSpace, generation: UInt64, now: TimeInterval,
                           locked: Bool, layout: Layout = .standard) -> Bool {
        !locked && target == bundle && current == space && generation == self.generation
            && now >= capturedAt && now - capturedAt <= layout.maxAge
    }
}

public struct SessionPolicy: Sendable {
    public enum Result: Equatable {
        case waiting(String)
        case preview(Suggestion)
        case tap(Suggestion)
    }

    private let layout: Layout
    private var settings: Settings
    private let armed: Bool
    private var lastStamp: FrameStamp?
    private var previous: Suggestion?
    private var consecutive = 0
    private var emptyFrames = 0
    private var attempts = 0
    private var lastAction: TimeInterval = -.infinity
    private var lastIntertitle: TimeInterval = -.infinity
    private var lastChoice: TimeInterval = -.infinity
    private var lastGuildEntry: TimeInterval = -.infinity
    private var firstObservation: TimeInterval = 0
    private var previousMenu = [String]()
    private var draw = UInt64.random(in: UInt64.min...UInt64.max)
    private var selectedAt: TimeInterval?
    private var dailyClosedAt: TimeInterval?
    private var lastKind: ActionKind?
    private var claim: (kind: ActionKind, time: TimeInterval)?
    private var tasks = TaskState()

    public func context(at now: Double) -> ScanContext { tasks.context(at: now, settings: settings) }

    /// Do not pay for screenshots the policy would necessarily discard. Use a fresh
    /// screenshot after this delay; time alone never proves the items have gone.
    public func pickupRefreshDelay(at now: TimeInterval) -> TimeInterval {
        tasks.pickupRefreshDelay(at: now)
    }

    public func awaitingReward(at now: TimeInterval) -> Bool {
        guard let claim else { return false }
        return now >= claim.time && now - claim.time < 12
    }

    /// 只有系统已确认派发的领取操作才能开启下一步。仅预览、被拒绝和不确定的触摸不算。
    public mutating func delivered(_ action: Suggestion, at time: TimeInterval) {
        guard armed else { return }
        if action.kind == .selectWaypoint { selectedAt = time }
        if action.kind == .dismissReward, claim?.kind == .daily, awaitingReward(at: time) {
            dailyClosedAt = time
        }
        tasks.delivered(action, at: time)
        switch action.kind {
        case .mail, .battlePass, .expedition, .daily, .rewardButton, .claimGift: claim = (action.kind, time)
        case .advance where claim?.kind == .daily && awaitingReward(at: time): break
        default: claim = nil
        }
    }

    public init(settings: Settings, armed: Bool, layout: Layout = .standard,
                lastFoodTime: TimeInterval = -.infinity) {
        self.settings = settings
        self.armed = armed
        self.layout = layout
        tasks = TaskState(lastFoodTime:lastFoodTime)
    }

    /// 异常前的候选帧不参与之后的两帧确认。保留冷却及重复计数。
    public mutating func invalidateFrames() {
        tasks.interrupt()
        claim = nil
        selectedAt = nil
        dailyClosedAt = nil
        lastStamp = nil
        consecutive = 0
        emptyFrames = 0
    }

    /// 保留点击冷却、已发次数和本轮模式，旧画面和之前的领奖凭据不再有效。
    public mutating func apply(_ settings: Settings) {
        self.settings = settings
        invalidateFrames()
    }

    public mutating func consider(_ analysis: Analysis, stamp: FrameStamp, now: TimeInterval,
                                  speech: SpeechState = .unavailable) -> Result {
        let limitAge = analysis.action?.kind == .liftRod || analysis.observation.fishingIdle
            ? min(layout.maxAge, ActionKind.liftRod.maximumFrameAge) : layout.maxAge
        let validTime = stamp.capturedAt <= now && now - stamp.capturedAt <= limitAge
        guard stamp.target == settings.region.rawValue, validTime else {
            if stamp.target != settings.region.rawValue { invalidateFrames() }
            else { consecutive = 0; tasks.breakSequence() }
            return .waiting(validTime ? "游戏不在前台" : "已舍弃过期画面")
        }
        if let lastStamp {
            guard stamp.capturedAt > lastStamp.capturedAt else { return .waiting("等待新画面") }
            if lastStamp.space != stamp.space || lastStamp.generation != stamp.generation {
                invalidateFrames()
            } else if stamp.capturedAt - lastStamp.capturedAt > layout.maxFrameGap {
                // A slow OCR pass must not count as two observations. The separately timed
                // receipt for an already delivered claim survives on the same screen/session.
                consecutive = 0
                emptyFrames = 0
                tasks.breakSequence()
            }
        }
        lastStamp = stamp
        // A frame captured during the collection animation cannot authorize a retry,
        // even if a slow OCR pass happens to finish after the animation has ended.
        if pickupRefreshDelay(at: stamp.capturedAt) > 0 {
            consecutive = 0
            return .waiting("等待全拾取结果")
        }
        let observed = analysis.observation
        tasks.observe(observed,at:now)
        if !awaitingReward(at: now) || observed.hasWorldAnchor ||
            (observed.hasDialogueAnchor && claim?.kind != .daily) || observed.hasIntertitle {
            claim = nil
        }
        let dailyFinished = dailyClosedAt.map { (0..<60).contains(now - $0) } ?? false
        var proposed = analysis.action
        // A stale yellow daily line can still be displayed when the guild menu
        // reopens. Only a delivered dismissal for this claim permits moving on.
        if dailyFinished && observed.guildMenu && proposed?.kind == .daily {
            proposed = CloudInteractions.decideGuild(observed, settings: settings, layout: layout,
                                                      dailyFinished: true).action
            if proposed == nil { consecutive = 0; return .waiting("已处理每日委托，等待可用的派遣入口") }
        }
        if proposed?.kind == .choose && settings.basics.choiceOrder == .random {
            proposed = Detector.choose(observed, settings: settings, layout: layout, draw: draw).action
        }
        guard let action = proposed else {
            consecutive = 0
            emptyFrames += 1
            if emptyFrames >= 2 {
                if !previousMenu.isEmpty { draw = UInt64.random(in: UInt64.min...UInt64.max) }
                previousMenu = []
                previous = nil
                attempts = 0
            }
            return .waiting(analysis.reason)
        }
        emptyFrames = 0
        if action.kind == .advance && !settings.basics.advanceDialogue {
            consecutive = 0
            return .waiting("普通对白由你推进")
        }
        if settings.tools.waitForSpeech && [.choose,.advance,.hangoutSkip].contains(action.kind) && speech != .quiet {
            consecutive = 0
            return .waiting(speech == .speaking ? "等待对话语音结束" : "等待游戏声音，若共享已停止请重新开始本轮")
        }
        if let reason = tasks.reasonToHold(action, settings: settings, now: now) {
            consecutive = 0
            return .waiting(reason)
        }
        if action.kind == .redispatch && claim?.kind != .expedition {
            consecutive = 0
            return .waiting("本轮尚未从派遣页领取，等待手动操作")
        }
        if action.kind == .dismissReward && claim == nil {
            consecutive = 0
            return .waiting("未确认本轮领取，不关闭弹窗")
        }
        let menu = action.kind == .choose ? observed.options.sorted { $0.rect.midY < $1.rect.midY }
            .map { Detector.optionKey($0.text) } : []
        let same = previous.map {
            $0.kind == action.kind && $0.identity == action.identity &&
            previousMenu == menu &&
            abs($0.point.x - action.point.x) <= 0.025 && abs($0.point.y - action.point.y) <= 0.018
        } ?? false
        if !same {
            consecutive = 0
            attempts = 0
        }
        previous = action
        previousMenu = menu
        if consecutive == 0 { firstObservation = stamp.capturedAt }
        consecutive += 1
        // 已确认的普通剧情只点固定安全位置，首帧即可推进。字幕指纹仅用于限制同一句的连续点击。
        let direct = action.kind == .advance && analysis.observation.hasDialogueAnchor &&
            analysis.observation.options.isEmpty && !analysis.observation.hasWorldAnchor
        let black = action.kind == .intertitle && analysis.observation.hasIntertitle
        let obs = analysis.observation
        // 首帧仅限已核实的云端触屏图标 + 完整字形。手动标记和仅靠 OCR 的弱证据仍须跨帧一致。
        let cloud = settings.cloudWorldAvailable(on: stamp.space.pixels)
        let verifiedRow = cloud && settings.usesPreset(.world, for: stamp.space.pixels) &&
            obs.hasWorldAnchor && !obs.hasDialogueAnchor &&
            obs.page == nil && !obs.hasIntertitle &&
            [.chest, .investigate, .pickup].contains(action.kind) &&
            obs.verifiedWorldRows.contains { $0.rect == action.rect && $0.text == action.label && obs.items.contains($0) } &&
            Detector.worldAction(obs, settings: settings, layout: layout).action == action
        let validStack = action.kind == .pickupAll && cloud && settings.canPickAll &&
            settings.usesPreset(.world, for: stamp.space.pixels) && obs.pickupStack != nil &&
            Detector.worldAction(obs, settings: settings, layout: layout).action == action
        let verifiedStack = validStack && obs.pickupStack?.trusted == true
        let verifiedPanel = cloud && action.kind == .teleport && obs.verifiedWaypoint && obs.verifiedMapPanel &&
            obs.page == .waypoint && PageActions.decide(obs, settings: settings, layout: layout).action == action
        let cooking: Bool
        if action.kind == .cook {
            guard let gauge = obs.gauge, obs.taskProof == action,
                  tasks.cooking.triggered(gauge,time:stamp.capturedAt) else { return .waiting("正在跟踪手动烹饪火候") }
            cooking = true
        } else { cooking = false }
        guard direct || black || cooking || verifiedRow || verifiedPanel || verifiedStack || consecutive >= layout.stableFrames else {
            return .waiting("正在复核\(action.kind.title)目标")
        }
        let timing = settings.basics.timing
        let stableFor = stamp.capturedAt - firstObservation
        let cooldown: Double
        switch action.kind {
        case .pickupAll: cooldown = 0.20
        case .pickup:
            cooldown = settings.tools.lootMode.usesFastRows && verifiedRow ? 0.16 :
                (verifiedRow && attempts == 0 ? 0.20 : layout.pickupCooldown)
        case .advance:
            guard stableFor >= TouchTiming.seconds(timing.dialogueMS) else { return .waiting("等待对白阅读时间") }
            cooldown = layout.advanceCooldown
        case .intertitle:
            // 进入黑幕后可直接响应；同类黑幕之间仍须间隔 1.2 秒。
            guard now - lastIntertitle > layout.intertitleCooldown else { return .waiting("等待黑幕切换") }
            cooldown = layout.advanceCooldown
        case .choose:
            let delay = obs.hangoutChoices ? timing.hangoutMS : timing.choiceMS
            guard stableFor >= TouchTiming.seconds(delay) else { return .waiting("等待选项阅读时间") }
            // 选项之间保留 1.5 秒冷却。由普通对白切换到选项时，只等正常的推进间隔。
            guard now - lastChoice >= layout.optionCooldown else { return .waiting("等待选项切换") }
            cooldown = layout.advanceCooldown
        case .chest, .investigate: cooldown = verifiedRow && attempts == 0 ? 0.25 : 0.85
        case .openExpedition, .daily:
            guard now - lastGuildEntry >= 4 else { return .waiting("等待探索派遣页面") }
            cooldown = layout.advanceCooldown
        case .selectWaypoint:
            guard stableFor >= TouchTiming.seconds(timing.waypointMS) else { return .waiting("等待地图选项稳定") }
            cooldown = 0.20
        case .teleport:
            if lastKind == .selectWaypoint {
                guard stamp.capturedAt - (selectedAt ?? lastAction) >= TouchTiming.seconds(timing.panelMS)
                else { return .waiting("等待新传送详情页") }
                cooldown = 0
            } else { cooldown = 0.8 }
        case .mail, .battlePass, .expedition, .redispatch, .dismissReward: cooldown = 0.8
        case .cook: cooldown = 0.1
        case .walkChest: cooldown = 1.2
        case .liftRod: cooldown = 0.2
        default: cooldown = 0.45
        }
        guard now - lastAction >= cooldown else { return .waiting("等待界面更新") }
        let limit = action.kind == .walkChest ? 2 :
            (action.kind.isPageAction || action.kind == .investigate || action.kind == .chest ? 1 : layout.maxTapsPerTarget)
        guard attempts < limit else { return .waiting("同一目标未变化，暂停重复操作") }
        if !armed {
            record(action, at: now)
            return .preview(action)
        }
        // 实际触摸还需要该用户的触屏界面标记。纯文字候选只能在预览模式显示。
        let confirmed: Bool
        switch action.kind {
        case .pickupAll:
            confirmed = validStack
        case .pickup, .chest, .investigate, .interact:
            confirmed = obs.hasWorldAnchor && !obs.hasDialogueAnchor && obs.page == nil && !obs.hasIntertitle &&
                Detector.worldAction(obs,settings:settings,layout:layout).action == action
        case .openExpedition, .daily:
            confirmed = cloud && CloudInteractions.decideGuild(obs, settings: settings, layout: layout,
                                                               dailyFinished: dailyFinished).action == action
        case .selectWaypoint, .teleport, .mail, .battlePass, .expedition, .redispatch, .dismissReward:
            confirmed = PageActions.decide(analysis.observation, settings: settings, layout: layout).action == action
        case .intertitle:
            confirmed = settings.dialogueEnabled && settings.basics.intertitles && black &&
                !analysis.observation.hasWorldAnchor && analysis.observation.options.isEmpty
        case .advance:
            confirmed = settings.dialogueEnabled && settings.basics.advanceDialogue &&
                obs.hasDialogueAnchor && obs.options.isEmpty && !obs.hasWorldAnchor && !obs.hasIntertitle
        case .choose:
            confirmed = settings.dialogueEnabled && (settings.choiceEnabled || settings.tools.hangout) &&
                obs.hasDialogueAnchor && !obs.markedOptions.isEmpty &&
                Detector.choose(obs,settings:settings,layout:layout,draw:draw).action == action
        case .hangoutSkip:
            confirmed = obs.taskProof == action && settings.dialogueEnabled && settings.tools.hangout &&
                settings.tools.skipHangout && obs.hasDialogueAnchor && !obs.hasWorldAnchor && obs.options.isEmpty
        case .openPotBag, .gadgetsTab, .selectPot, .placePot, .potTravel:
            confirmed = cloud && settings.usesPreset(.world, for: stamp.space.pixels) &&
                tasks.verified(action, obs: obs, settings: settings, now: now, layout: layout)
        case .liftRod:
            confirmed = settings.fishingReady(on: stamp.space.pixels) &&
                Fishing.verified(action, obs, settings: settings, layout: layout)
        default:
            confirmed = tasks.verified(action,obs:obs,settings:settings,now:now,layout:layout)
        }
        guard confirmed else { return .waiting("需先用本机横屏截图标定对应图标") }
        record(action, at: now)
        return .tap(action)
    }

    private mutating func record(_ action: Suggestion, at now: TimeInterval) {
        lastAction = now
        lastKind = action.kind
        if action.kind == .intertitle { lastIntertitle = now }
        if action.kind == .choose { lastChoice = now }
        if action.kind == .openExpedition { lastGuildEntry = now }
        if action.kind == .selectWaypoint { selectedAt = now }
        attempts += 1
        consecutive = 0
    }
}
