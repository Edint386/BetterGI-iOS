import Foundation

public enum ChoiceOrder: String, CaseIterable, Codable, Sendable {
    case last, first, single, keywords, random

    public var name: String {
        switch self {
        case .last: "最下方"
        case .first: "最上方"
        case .single: "只选唯一选项"
        case .keywords: "只选优先词"
        case .random: "随机选择"
        }
    }
}

/// Delays start when a target is first observed. A timer never authorizes a tap.
public struct TouchTiming: Codable, Sendable {
    public var dialogueMS = 0
    public var choiceMS = 0
    public var hangoutMS = 0
    public var waypointMS = 200
    public var panelMS = 50

    public init() {}
    static func seconds(_ value: Int) -> Double { Double(min(5000, max(0, value))) / 1000 }
}

public struct BasicOptions: Codable, Sendable {
    public var intertitles = true
    public var chests = false
    public var investigate = false
    public var teleport = false
    private var selectPoint: Bool?
    public var selectTeleportPoint: Bool {
        get { selectPoint ?? true }
        set { selectPoint = newValue }
    }
    public var mail = false
    public var battlePass = false
    public var expeditions = false
    private var openFromGuild: Bool?
    public var enterExpeditions: Bool {
        get { openFromGuild ?? true }
        set { openFromGuild = newValue }
    }
    public var redispatch = false
    public var dismissRewards = false
    public var choiceOrder: ChoiceOrder = .last
    // Keep old preferences decodable without opting anyone into new choices.
    private var advanceEnabled: Bool?
    private var preferGold: Bool?
    private var delays: TouchTiming?
    public var advanceDialogue: Bool {
        get { advanceEnabled ?? true }
        set { advanceEnabled = newValue }
    }
    public var preferHighlighted: Bool {
        get { preferGold ?? false }
        set { preferGold = newValue }
    }
    public var timing: TouchTiming {
        get { delays ?? TouchTiming() }
        set { delays = newValue }
    }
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
    var needsWorld: Bool { pickupEnabled || basics.worldActions || needsWorldTools }
    var hasActions: Bool { needsWorld || dialogueEnabled || basics.pageActions || hasIndependentTools }

    /// 预览可演示未标定的拾取。真实操作只启用一开始就具备标记的能力。
    func active(armed: Bool, screen: CGSize) -> Settings {
        guard armed else { return self }
        var active = self
        if tools.autoHook && !fishingReady(on: screen) { active.tools.autoHook = false }
        if tools.claimGifts && !giftReady(on: screen) { active.tools.claimGifts = false }
        if !usesPreset(.world, for: screen) {
            active.tools.lootMode = .allow
            active.tools.fuzzyLoot = false
            active.tools.lowHealth = false
            active.tools.walkToChest = false
            active.tools.cooldowns = false
            active.tools.openMail = false
            active.tools.openPass = false
            active.tools.openBag = false
            active.tools.pot = .off
        }
        if !hasMarker(.world, for: screen) {
            active.pickupEnabled = false
            active.basics.chests = false
            active.basics.investigate = false
            active.tools.extraInteractions = false
            active.tools.walkToChest = false
            active.tools.cooldowns = false
            active.tools.openMail = false
            active.tools.openPass = false
            active.tools.openBag = false
        }
        active.dialogueEnabled = dialogueEnabled && hasMarker(.dialogue, for: screen)
        active.choiceEnabled = active.dialogueEnabled && choiceEnabled && hasMarker(.choice, for: screen)
        active.tools.hangout = active.dialogueEnabled && tools.hangout && hasMarker(.choice, for: screen)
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

    static func choose(_ obs: Observation, settings: Settings, layout: Layout, draw: UInt64 = 0) -> Analysis {
        func hold(_ why: String) -> Analysis { Analysis(observation: obs, action: nil, reason: why) }
        let policy = settings.basics
        guard settings.choiceEnabled || settings.tools.hangout else { return hold("有剧情选项，等待手动选择") }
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
              rows.allSatisfy({ row in obs.markedOptions.contains(row) &&
                  (layout.rect(layout.optionList).contains(row.rect.middle) ||
                    (settings.tools.hangout && obs.hangoutChoices && Hangout.sides.contains(where: { $0.contains(row.rect.middle) })))
              }) else {
            return hold("选项气泡未全部确认")
        }
        if settings.tools.hangout {
            let keys = settings.tools.selectedWords.map(clean).filter { $0.count >= 2 }
            let hits = rows.filter { row in containsAny(row.text, keys) }
            guard hits.count == 1, let selected = hits.first else {
                return hold(hits.isEmpty ? "未命中邀约路线，等待手动选择" : "邀约路线匹配到多行，等待手动选择")
            }
            return Analysis(observation: obs, action: Suggestion(.choose, label: selected.text,
                point: selected.rect.middle, rect: selected.rect, identity: optionKey(selected.text)),
                reason: "邀约路线 · 唯一匹配")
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
            let highlighted = rows.filter { obs.highlightedOptions.contains($0) }
            if policy.preferHighlighted && !highlighted.isEmpty {
                guard highlighted.count == 1 else { return hold("有多个金色选项，等待手动选择") }
                picked = highlighted[0]
                reason = "普通对白 · 唯一金色选项"
            } else {
                if policy.choiceOrder == .random {
                    // One draw per menu, never a fresh draw per screenshot.
                    var h = Hasher()
                    h.combine(draw)
                    for row in rows { h.combine(optionKey(row.text)) }
                    picked = rows[Int(UInt(bitPattern: h.finalize()) % UInt(rows.count))]
                } else {
                    picked = policy.choiceOrder == .last ? rows.last : rows.first
                }
                reason = "普通对白 · " + policy.choiceOrder.name
            }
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

    static func additionalInteraction(_ text: String, settings: Settings, layout: Layout) -> Bool {
        guard settings.tools.extraInteractions, text != "调查", text.count >= 2, text.count <= 12,
              settings.tools.interactions.map(clean).contains(text),
              !containsAny(text, layout.sensitiveTerms + ["传送","进入","离开","对话","商店","开启","宝箱","挑战","献祭"])
        else { return false }
        return ["挖掘","查看","采集","拾取","调查","采摘","搜索","阅读","触摸"].contains(where: text.hasPrefix)
    }

    static func worldAction(_ obs: Observation, settings: Settings, layout: Layout) -> Analysis {
        func hold(_ why: String) -> Analysis { Analysis(observation: obs, action: nil, reason: why) }
        if settings.anchors[.world] != nil && !obs.hasWorldAnchor {
            return hold(settings.basics.pageActions ? "等待大世界或已开启功能对应的页面" : "等待大世界标记")
        }
        guard !obs.items.isEmpty else { return hold("未找到可操作提示") }
        let blocked = Set(settings.basics.excludedItems.map(clean))
        let allowed = settings.pickupNames
        let chestNames = Set(layout.chestNames.map(clean))
        let rows = obs.items.sorted { $0.rect.midY < $1.rect.midY }
        let stack = settings.canPickAll && obs.hasWorldAnchor && !obs.interactionIconVisible &&
            !obs.hasDialogueAnchor && !obs.hasIntertitle && obs.page == nil ? obs.pickupStack : nil
        var first: Analysis?
        var pickups = 0
        for item in rows {
            let text = clean(item.text)
            guard !text.isEmpty, !blocked.contains(text), !containsAny(text, layout.sensitiveTerms),
                  item.confidence >= layout.minConfidence,
                  layout.rect(layout.pickup).contains(item.rect.middle),
                  (0.014...0.078).contains(item.rect.height) else { continue }
            let type: ActionKind
            var name = text
            if chestNames.contains(text) {
                guard settings.basics.chests else { continue }
                type = .chest
            } else if text == "调查" {
                guard settings.basics.investigate else { continue }
                type = .investigate
            } else if additionalInteraction(text, settings: settings, layout: layout), obs.hasWorldAnchor {
                type = .interact
            } else {
                if settings.tools.lootMode != .allow {
                    guard !Settings.betterGIDeny.isEmpty else { return hold("内置黑名单未载入，暂停拾取") }
                    if Settings.betterGIDeny.contains(text) {
                        guard settings.tools.personalOverrides && settings.allowedItems.map(clean).contains(text) else { continue }
                    }
                }
                if settings.tools.lootMode == .allow && settings.tools.fuzzyLoot && !allowed.contains(text),
                   obs.hasWorldAnchor, obs.visibleDrops.contains(item),
                   let hit = Settings.fuzzyDrop(text,allowed:allowed) {
                    name = hit
                }
                let quickIcon = settings.tools.lootMode.usesFastRows && blocked.isEmpty && obs.immediateLoot.contains(item)
                let colored = settings.tools.lootMode != .allow && obs.hasWorldAnchor && obs.visibleDrops.contains(item)
                    && (2...16).contains(text.count) && !containsAny(text, ["任务","开启","商会","秘境","挑战","消耗","供奉"])
                guard settings.pickupEnabled, allowed.contains(name) || colored || quickIcon,
                      !blocked.contains(name), !containsAny(name,layout.sensitiveTerms),
                      !containsAny(text, layout.excludedInteractions), !text.hasPrefix("调查") else { continue }
                type = .pickup
            }
            let reason = type == .pickup ? (allowed.contains(text) ? "物品名称与白名单完全匹配" :
                (obs.immediateLoot.contains(item) ? "已核对彩色物品行" : "物品行通过排除名单检查")) : "识别到大世界交互 · " + text
            if first == nil {
                let single = Analysis(observation: obs, action: Suggestion(type, label: name, point: item.rect.middle, rect: item.rect),
                                      reason: name == text ? reason : "识别到白名单易错字 · " + name)
                guard stack != nil else { return single }
                first = single
            }
            if type == .pickup { pickups += 1 }
        }
        if let stack, pickups == rows.count, stack.rows == rows {
            return stack.analysis(obs, height: settings.tools.pickupHeight)
        }
        if let first { return first }
        return hold("没有符合规则的物品或交互")
    }
}
