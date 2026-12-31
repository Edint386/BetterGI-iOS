import CoreGraphics
import Foundation

public enum PotDirection: String, Codable, CaseIterable, Sendable {
    case off, enter, leave
    public var title: String {
        switch self {
        case .off: "关闭"
        case .enter: "进入"
        case .leave: "离开"
        }
    }

    func matches(_ text: String) -> Bool {
        guard self != .off else { return false }
        let name = Detector.clean(text)
        return ["尘歌壶", "「尘歌壶」", "『尘歌壶』"].contains { name == title + $0 }
    }
}

extension Settings {
    var placesPot: Bool { tools.pot != .off && tools.placePot }
}

/// Each step requires fresh visual evidence and the preceding inventory delivery.
/// A generic confirmation, a tap on the map, or an inventory already open at
/// session start is never permission to place a gadget.
enum SereniteaPot {
    static let bagActions: [ActionKind] = [.openPotBag, .gadgetsTab, .selectPot]
    static let forbidden = DailyPanels.forbidden + ["确认", "确定", "删除", "摧毁", "是否", "多人游戏", "邀请", "拜访", "不足", "切换洞天"]
    static let grid = CGRect(x: 0.02, y: 0.12, width: 0.62, height: 0.68)
    static let details = CGRect(x: 0.65, y: 0.09, width: 0.335, height: 0.45)
    static let footer = CGRect(x: 0.63, y: 0.76, width: 0.355, height: 0.218)
    static let vocabulary = ["背包", "小道具", "尘歌壶", "放置", "进入尘歌壶", "离开尘歌壶"]

    static func inventory(
        _ words: [Label], icons: [ControlRole: Label], settings: Settings,
        context: ScanContext, layout: Layout
    ) -> Analysis? {
        guard settings.placesPot, !context.potUsed, let prior = context.preceding, bagActions.contains(prior) else { return nil }
        func hold(_ message: String) -> Analysis {
            Analysis(observation: Observation(), action: nil, reason: message)
        }
        guard !words.contains(where: { Detector.containsAny($0.text, forbidden) }) else {
            return hold("背包内有其他确认或操作，暂停放置尘歌壶")
        }
        func matches(_ titles: [String], _ area: CGRect) -> [Label] {
            words.filter { titles.contains(Detector.clean($0.text)) && area.contains($0.rect.middle) &&
                (0.011...0.085).contains($0.rect.height) }
        }
        let headers = matches(["背包","背包-小道具","小道具"], CGRect(x: 0, y: 0, width: 0.38, height: 0.18))
        guard let heading = headers.first, headers.count == 1, heading.confidence >= layout.minConfidence else {
            return hold("等待确认背包或小道具标题")
        }
        func suggest(_ kind: ActionKind, _ label: Label, _ why: String) -> Analysis {
            guard !label.rect.intersects(heading.rect), label.confidence >= layout.minConfidence else {
                return hold("尘歌壶控件未确认")
            }
            var obs = Observation()
            obs.pageLabels = [heading]
            obs.controls = [label]
            return .task(obs, kind, label, why, identity: "尘歌壶")
        }
        let detail = matches(["尘歌壶"], details)
        let buttons = matches(["放置"], footer)
        if !detail.isEmpty {
            guard detail.count == 1, detail[0].confidence >= layout.minConfidence,
                  buttons.count == 1, let button = buttons.first else {
                return hold("等待尘歌壶详情和唯一放置按钮")
            }
            return suggest(.placePot, button, "已核对背包内的尘歌壶详情与放置按钮")
        }
        guard prior != .selectPot else { return hold("等待尘歌壶详情，未确认时不放置") }
        let items = matches(["尘歌壶"], grid)
        if items.count > 1 { return hold("有多个尘歌壶候选，等待手动选择") }
        let gadgetPage = heading.text.contains("小道具") || prior == .gadgetsTab
        if let item = items.first ?? (gadgetPage ? icons[.potItem] : nil) {
            return suggest(.selectPot, item, "选择尘歌壶，下一帧核对详情")
        }
        if prior == .openPotBag && !gadgetPage {
            let tabs = matches(["小道具"], ControlRole.gadgets.region)
            guard tabs.count <= 1, let tab = tabs.first ?? icons[.gadgets] else {
                return hold("未识别小道具分类，可在附加图标中学习")
            }
            return suggest(.gadgetsTab, tab, "本轮已打开背包，切换到小道具")
        }
        return hold("等待唯一尘歌壶物品，可在附加图标中学习")
    }

    static func travel(_ obs: Observation, settings: Settings, layout: Layout) -> Analysis? {
        guard let row = obs.potRow, obs.hasWorldAnchor, !obs.hasDialogueAnchor, !obs.hasIntertitle,
              obs.page == nil, obs.items.isEmpty, settings.tools.pot.matches(row.text),
              row.confidence >= layout.minConfidence, layout.rect(layout.pickup).contains(row.rect.middle),
              !Detector.containsAny(row.text, settings.basics.pauseWords),
              !settings.basics.excludedItems.map(Detector.clean).contains(row.text) else { return nil }
        return .task(obs, .potTravel, row, "已确认当前方向和尘歌壶交互行")
    }
}
