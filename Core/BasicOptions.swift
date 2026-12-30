import Foundation

public enum ChoiceOrder: String, CaseIterable, Codable, Sendable {
    case last, first, single, keywords

    public var name: String {
        switch self {
        case .last: "最下方"
        case .first: "最上方"
        case .single: "只选唯一选项"
        case .keywords: "只选优先词"
        }
    }
}

public struct BasicOptions: Codable, Sendable {
    public var intertitles = true
    public var chests = false
    public var investigate = false
    public var teleport = false
    public var mail = false
    public var battlePass = false
    public var expeditions = false
    public var redispatch = false
    public var dismissRewards = false
    public var choiceOrder: ChoiceOrder = .last
    public var preferredWords = [String]()
    public var pauseWords = [String]()
    public var excludedItems = [String]()

    public init() {}

    public var worldActions: Bool { chests || investigate }
    public var pageActions: Bool { teleport || mail || battlePass || expeditions }
    public var hasClaim: Bool { mail || battlePass || expeditions }

    public var enabledTitles: [String] {
        var names = [String]()
        if chests { names.append("宝箱") }
        if investigate { names.append("调查") }
        if teleport { names.append("传送") }
        if mail { names.append("邮件") }
        if battlePass { names.append("纪行") }
        if expeditions { names.append(redispatch ? "领取与再派遣" : "派遣") }
        if hasClaim && dismissRewards { names.append("收起奖励") }
        return names
    }
}

public extension Settings {
    var needsWorld: Bool { pickupEnabled || basics.worldActions }
    var hasActions: Bool { needsWorld || dialogueEnabled || basics.pageActions }
    var worldReady: Bool { needsWorld && anchors[.world] != nil }

    /// 预览可演示未标定的拾取。真实操作只启用一开始就具备标记的能力。
    func active(armed: Bool, duo: Bool) -> Settings {
        guard armed else { return self }
        var active = self
        if anchors[.world] == nil {
            active.pickupEnabled = false
            active.basics.chests = false
            active.basics.investigate = false
        }
        active.dialogueEnabled = dialogueEnabled && (duo || anchors[.dialogue] != nil)
        active.choiceEnabled = active.dialogueEnabled && choiceEnabled && (duo || anchors[.choice] != nil)
        return active
    }
}

extension Detector {
    static func containsAny(_ label: String, _ words: [String]) -> Bool {
        let text = clean(label)
        return words.contains { word in
            let key = clean(word)
            return !key.isEmpty && text.contains(key)
        }
    }

    /// 仅用于比较同一行。Vision 可能把描边的右括号漏掉，文字本身、数字和内部标点必须一致。
    static func optionKey(_ text: String) -> String {
        clean(text).trimmingCharacters(in: CharacterSet(charactersIn: "()。"))
    }

    static func choose(_ obs: Observation, settings: Settings, layout: Layout) -> Analysis {
        func hold(_ why: String) -> Analysis { Analysis(observation: obs, action: nil, reason: why) }
        let policy = settings.basics
        guard settings.choiceEnabled else { return hold("有剧情选项，等待手动选择") }
        let rows = obs.options.sorted { $0.rect.midY < $1.rect.midY }
        guard !rows.contains(where: { containsAny($0.text, layout.sensitiveTerms) }) else {
            return hold("选项涉及确认或消耗，等待手动处理")
        }
        guard !rows.contains(where: { containsAny($0.text, policy.pauseWords) }) else {
            return hold("命中暂停词，等待手动选择")
        }
        guard rows.allSatisfy({ $0.confidence >= layout.minConfidence && !optionKey($0.text).isEmpty }) else {
            return hold("选项文字置信度不足，等待手动选择")
        }
        guard !rows.isEmpty, rows.count == obs.markedOptions.count,
              rows.allSatisfy({ obs.markedOptions.contains($0) && layout.rect(layout.optionList).contains($0.rect.middle) }) else {
            return hold("选项气泡未全部确认")
        }
        if policy.choiceOrder == .single && rows.count != 1 {
            return hold("有多条对白，等待手动选择")
        }
        var picked: Label?
        for word in policy.preferredWords {
            let hits = rows.filter { containsAny($0.text, [word]) }
            if hits.count > 1 { return hold("优先词匹配到多项，等待手动选择") }
            if let hit = hits.first {
                picked = hit
                break
            }
        }
        let reason: String
        if picked != nil {
            reason = "普通对白 · 命中优先词"
        } else {
            guard policy.choiceOrder != .keywords else { return hold("未匹配优先词，等待手动选择") }
            picked = policy.choiceOrder == .last ? rows.last : rows.first
            reason = "普通对白 · " + policy.choiceOrder.name
        }
        guard let option = picked else { return hold("等待普通选项") }
        return Analysis(observation: obs,
                        action: Suggestion(.choose, label: option.text, point: option.rect.middle, rect: option.rect,
                                           identity: optionKey(option.text)),
                        reason: reason)
    }

    static func refinedWorldLabels(_ original: [Label], alternate: [Label], layout: Layout) -> [Label] {
        original.map { first in
            guard first.confidence < layout.minConfidence else { return first }
            let hits = alternate.filter { next in
                next.confidence >= layout.minConfidence &&
                    (layout.chestNames.contains(clean(next.text)) || clean(next.text) == "调查") &&
                    abs(first.rect.midY - next.rect.midY) < min(first.rect.height, next.rect.height) / 2 &&
                    first.rect.intersection(next.rect).width >= min(first.rect.width, next.rect.width) * 0.75
            }
            return hits.count == 1 ? hits[0] : first
        }
    }

    static func worldAction(_ obs: Observation, settings: Settings, layout: Layout) -> Analysis {
        func hold(_ why: String) -> Analysis { Analysis(observation: obs, action: nil, reason: why) }
        if settings.anchors[.world] != nil && !obs.hasWorldAnchor {
            return hold(settings.basics.pageActions ? "等待大世界或已开启功能对应的页面" : "等待大世界标记")
        }
        let blocked = Set(settings.basics.excludedItems.map(clean))
        let allowed = Set(settings.allowedItems.map(clean))
        let chestNames = Set(layout.chestNames.map(clean))
        let rows = obs.items.sorted { $0.rect.midY < $1.rect.midY }
        for item in rows {
            let text = clean(item.text)
            guard !text.isEmpty, !blocked.contains(text), !containsAny(text, layout.sensitiveTerms),
                  item.confidence >= layout.minConfidence,
                  layout.rect(layout.pickup).contains(item.rect.middle),
                  (0.014...0.078).contains(item.rect.height) else { continue }
            let type: ActionKind
            if chestNames.contains(text) {
                guard settings.basics.chests else { continue }
                type = .chest
            } else if text == "调查" {
                guard settings.basics.investigate else { continue }
                type = .investigate
            } else {
                guard settings.pickupEnabled, allowed.contains(text),
                      !containsAny(text, layout.excludedInteractions) else { continue }
                type = .pickup
            }
            let reason = type == .pickup ? "物品名称与白名单完全匹配" : "识别到大世界交互 · " + text
            return Analysis(observation: obs, action: Suggestion(type, label: text, point: item.rect.middle, rect: item.rect),
                            reason: reason)
        }
        return hold(obs.items.isEmpty ? "未找到可操作提示" : "没有符合规则的物品或交互")
    }
}
