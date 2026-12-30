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
    private let settings: Settings
    private let armed: Bool
    private var lastStamp: FrameStamp?
    private var previous: Suggestion?
    private var consecutive = 0
    private var emptyFrames = 0
    private var attempts = 0
    private var lastAction: TimeInterval = -.infinity
    private var lastIntertitle: TimeInterval = -.infinity
    private var lastChoice: TimeInterval = -.infinity
    private var claim: (kind: ActionKind, time: TimeInterval)?

    public func awaitingReward(at now: TimeInterval) -> Bool {
        guard let claim else { return false }
        return now >= claim.time && now - claim.time < 12
    }

    /// 只有系统已确认派发的领取操作才能开启下一步。仅预览、被拒绝和不确定的触摸不算。
    public mutating func delivered(_ action: Suggestion, at time: TimeInterval) {
        guard armed else { return }
        switch action.kind {
        case .mail, .battlePass, .expedition: claim = (action.kind, time)
        default: claim = nil
        }
    }

    public init(settings: Settings, armed: Bool, layout: Layout = .standard) {
        self.settings = settings
        self.armed = armed
        self.layout = layout
    }

    /// 异常前的候选帧不参与之后的两帧确认。保留冷却及重复计数。
    public mutating func invalidateFrames() {
        claim = nil
        lastStamp = nil
        consecutive = 0
        emptyFrames = 0
    }

    public mutating func consider(_ analysis: Analysis, stamp: FrameStamp, now: TimeInterval) -> Result {
        let validTime = stamp.capturedAt <= now && now - stamp.capturedAt <= layout.maxAge
        guard stamp.target == settings.region.rawValue, validTime else {
            consecutive = 0
            return .waiting(validTime ? "游戏不在前台" : "已舍弃过期画面")
        }
        if let lastStamp {
            guard stamp.capturedAt > lastStamp.capturedAt else { return .waiting("等待新画面") }
            if stamp.capturedAt - lastStamp.capturedAt > layout.maxFrameGap || lastStamp.space != stamp.space ||
                lastStamp.generation != stamp.generation {
                consecutive = 0
            }
        }
        lastStamp = stamp
        if !awaitingReward(at: now) || analysis.observation.hasWorldAnchor || analysis.observation.hasDialogueAnchor || analysis.observation.hasIntertitle {
            claim = nil
        }
        guard let action = analysis.action else {
            consecutive = 0
            emptyFrames += 1
            if emptyFrames >= 2 {
                previous = nil
                attempts = 0
            }
            return .waiting(analysis.reason)
        }
        emptyFrames = 0
        if action.kind == .redispatch && claim?.kind != .expedition {
            consecutive = 0
            return .waiting("本轮尚未从派遣页领取，等待手动操作")
        }
        if action.kind == .dismissReward && claim == nil {
            consecutive = 0
            return .waiting("未确认本轮领取，不关闭弹窗")
        }
        let same = previous.map {
            $0.kind == action.kind && $0.identity == action.identity &&
            abs($0.point.x - action.point.x) <= 0.025 && abs($0.point.y - action.point.y) <= 0.018
        } ?? false
        if !same {
            consecutive = 0
            attempts = 0
        }
        previous = action
        consecutive += 1
        // 已确认的普通剧情只点固定安全位置，首帧即可推进。字幕指纹仅用于限制同一句的连续点击。
        let direct = action.kind == .advance && analysis.observation.hasDialogueAnchor &&
            analysis.observation.options.isEmpty && !analysis.observation.hasWorldAnchor
        let black = action.kind == .intertitle && analysis.observation.hasIntertitle
        guard direct || black || consecutive >= layout.stableFrames else {
            return .waiting("正在复核\(action.kind.title)目标")
        }
        let cooldown: Double
        switch action.kind {
        case .pickup: cooldown = layout.pickupCooldown
        case .advance: cooldown = layout.advanceCooldown
        case .intertitle:
            // 进入黑幕后可直接响应；同类黑幕之间仍须间隔 1.2 秒。
            guard now - lastIntertitle > layout.intertitleCooldown else { return .waiting("等待黑幕切换") }
            cooldown = layout.advanceCooldown
        case .choose:
            // 选项之间保留 1.5 秒冷却。由普通对白切换到选项时，只等正常的推进间隔。
            guard now - lastChoice >= layout.optionCooldown else { return .waiting("等待选项切换") }
            cooldown = layout.advanceCooldown
        case .chest, .investigate: cooldown = 0.85
        case .teleport, .mail, .battlePass, .expedition, .redispatch, .dismissReward: cooldown = 0.8
        }
        guard now - lastAction >= cooldown else { return .waiting("等待界面更新") }
        let limit = action.kind.isPageAction || action.kind == .investigate || action.kind == .chest ? 1 : layout.maxTapsPerTarget
        guard attempts < limit else { return .waiting("同一目标未变化，暂停重复操作") }
        if !armed {
            record(action, at: now)
            return .preview(action)
        }
        // 实际触摸还需要该用户的触屏界面标记。纯文字候选只能在预览模式显示。
        let confirmed: Bool
        switch action.kind {
        case .pickup:
            confirmed = settings.pickupEnabled && analysis.observation.hasWorldAnchor
        case .chest:
            confirmed = settings.basics.chests && analysis.observation.hasWorldAnchor
        case .investigate:
            confirmed = settings.basics.investigate && analysis.observation.hasWorldAnchor
        case .teleport, .mail, .battlePass, .expedition, .redispatch, .dismissReward:
            confirmed = PageActions.decide(analysis.observation, settings: settings, layout: layout).action == action
        case .intertitle:
            confirmed = settings.dialogueEnabled && settings.basics.intertitles && black &&
                !analysis.observation.hasWorldAnchor && analysis.observation.options.isEmpty
        case .advance:
            confirmed = settings.dialogueEnabled && analysis.observation.hasDialogueAnchor
        case .choose:
            confirmed = settings.dialogueEnabled && settings.choiceEnabled &&
                analysis.observation.hasDialogueAnchor && !analysis.observation.markedOptions.isEmpty
        }
        guard confirmed else { return .waiting("需先用本机横屏截图标定对应图标") }
        record(action, at: now)
        return .tap(action)
    }

    private mutating func record(_ action: Suggestion, at now: TimeInterval) {
        lastAction = now
        if action.kind == .intertitle { lastIntertitle = now }
        if action.kind == .choose { lastChoice = now }
        attempts += 1
        consecutive = 0
    }
}
