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

    public init(settings: Settings, armed: Bool, layout: Layout = .standard) {
        self.settings = settings
        self.armed = armed
        self.layout = layout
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
        guard direct || consecutive >= layout.stableFrames else {
            return .waiting("正在复核\(action.kind.title)目标")
        }
        let cooldown: Double
        switch action.kind {
        case .pickup: cooldown = layout.pickupCooldown
        case .advance: cooldown = layout.advanceCooldown
        case .choose: cooldown = layout.optionCooldown
        }
        guard now - lastAction >= cooldown else { return .waiting("等待界面更新") }
        guard attempts < layout.maxTapsPerTarget else { return .waiting("同一目标未变化，暂停重复操作") }
        if !armed {
            // 观察模式也必须使用相同的冷却和重复上限，避免把静止帧数当成建议次数。
            lastAction = now
            attempts += 1
            consecutive = 0
            return .preview(action)
        }
        // 实际触摸还需要该用户的触屏界面标记。纯文字候选只能在预览模式显示。
        let confirmed: Bool
        switch action.kind {
        case .pickup:
            confirmed = settings.pickupEnabled && analysis.observation.hasWorldAnchor
        case .advance:
            confirmed = settings.dialogueEnabled && analysis.observation.hasDialogueAnchor
        case .choose:
            confirmed = settings.dialogueEnabled && settings.choiceEnabled &&
                analysis.observation.hasDialogueAnchor && !analysis.observation.markedOptions.isEmpty
        }
        guard confirmed else { return .waiting("需先用本机横屏截图标定对应图标") }
        lastAction = now
        attempts += 1
        consecutive = 0
        return .tap(action)
    }
}
