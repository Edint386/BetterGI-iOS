import Foundation
import CoreGraphics

/// 仅在用户已经打开目标页面后检查明确的按钮；不处理通用确认、付款或删除。
public enum GamePage: String, Sendable {
    case mapList, waypoint, mail, battlePass, expedition, rewards
}

enum PageActions {
    static let header = CGRect(x: 0, y: 0, width: 1, height: 0.175)
    static let mapHeader = CGRect(x: 0.505, y: 0, width: 0.485, height: 0.14)
    static let rewardHeader = CGRect(x: 0.22, y: 0.10, width: 0.56, height: 0.36)
    static let footer = CGRect(x: 0.015, y: 0.735, width: 0.97, height: 0.255)
    static let mapFooter = CGRect(x: 0.56, y: 0.775, width: 0.425, height: 0.215)
    static let titleWords = ["传送锚点", "七天神像", "邮件", "邮箱", "收件箱", "纪行", "纪行任务", "探索派遣"]
    static let rewardWords = ["获得物品", "获得奖励", "探索派遣奖励", "派遣奖励"]
    static let controls = ["传送", "全部领取", "一键领取", "再次派遣", "重新派遣", "点击空白区域继续", "点击空白处继续", "点击空白处关闭"]
    static let prohibited = ["购买", "充值", "兑换", "支付", "删除", "消耗", "补充", "解锁", "开通", "确认", "确定", "原石", "树脂", "创世结晶"]

    static func identify(_ labels: [Label], options: BasicOptions, threshold: Double,
                         extraReward: Bool = false) -> GamePage? {
        var pages = Set<GamePage>()
        for item in labels where item.confidence >= threshold {
            let text = Detector.clean(item.text)
            let point = item.rect.middle
            if options.teleport && mapHeader.contains(point) &&
               (text == "传送锚点" || text == "七天神像" || text.hasPrefix("七天神像-") || text.hasPrefix("七天神像·")) {
                pages.insert(.waypoint)
            }
            if point.x < 0.45 && header.contains(point) {
                if options.mail && ["邮件", "邮箱", "收件箱"].contains(text) { pages.insert(.mail) }
                if options.battlePass && ["纪行", "纪行任务", "大地纪行", "纪行等级"].contains(text) { pages.insert(.battlePass) }
                if options.expeditions && text == "探索派遣" { pages.insert(.expedition) }
            }
            if (options.hasClaim || extraReward) && rewardHeader.contains(point) && rewardWords.contains(text) &&
                ((options.expeditions && options.redispatch) || options.dismissRewards) {
                pages.insert(.rewards)
            }
        }
        return pages.count == 1 ? pages.first : nil
    }

    static func scan(_ gray: GrayScreen, settings: Settings, layout: Layout,
                     afterClaim: Bool, detailImage: () throws -> CGImage) throws -> Observation? {
        let options = settings.basics
        let extra = afterClaim && options.dismissRewards && (settings.tools.claimAll || settings.tools.dailyReward)
        guard options.pageActions || extra, gray.hasEdges(in: footer) else { return nil }
        let longScreen = Double(gray.width) / Double(gray.height) >= 1.9
        let mapArea = longScreen ? CGRect(x: 0.66, y: 0, width: 0.34, height: 0.11) : mapHeader
        let mapPossible = options.teleport && gray.hasEdges(in: mapArea)
        let claimPossible = options.hasClaim && gray.hasEdges(in: CGRect(x: 0, y: 0, width: 0.48, height: header.height))
        let popupPossible = afterClaim && (options.hasClaim || extra) && (options.dismissRewards || settings.permitsRepeatExpedition)
            && gray.hasEdges(in: rewardHeader)
        guard mapPossible || claimPossible || popupPossible else { return nil }
        let image = try detailImage()
        func readTitle(_ roi: CGRect, vocabulary: [String]) throws -> [Label] {
            let first = try Detector.read(image, in: roi, vocabulary: vocabulary)
            guard first.contains(where: { $0.confidence < layout.minConfidence && vocabulary.contains($0.text) }) else {
                return first
            }
            let alternative = try Detector.read(image, in: roi, vocabulary: vocabulary, inverted: true)
            return confirmedControls(first, secondRead: alternative, threshold: layout.minConfidence, allowed: vocabulary)
        }
        var labels = [Label]()
        var page: GamePage?
        // 弹窗只在本轮领取之后查看。打开助手时恰好停在某个弹窗不构成领取证据。
        if popupPossible {
            labels = try readTitle(rewardHeader, vocabulary: rewardWords)
            page = identify(labels, options: options, threshold: layout.minConfidence,extraReward:extra)
        }
        if page == nil && mapPossible {
            // 长屏地图的右侧栏较窄。独立裁剪标题以免把地图浮层和标题识别成一行。
            labels = try readTitle(mapArea, vocabulary: titleWords)
            page = identify(labels, options: options, threshold: layout.minConfidence)
        }
        if page == nil && (claimPossible || mapPossible) {
            // 右侧单独裁剪时标题可能贴着边缘，改用整条标题栏核对。仍要求位置和名称均相符。
            labels = try readTitle(header, vocabulary: titleWords)
            page = identify(labels, options: options, threshold: layout.minConfidence)
        }
        guard let page else { return nil }
        var obs = Observation()
        obs.page = page
        obs.pageLabels = labels
        let controlArea = page == .waypoint ? mapFooter : footer
        obs.controls = try Detector.read(image, in: controlArea, vocabulary: controls)
        // 小字号标签即使被认对也可能置信度不足。只对同名、同位置的按钮做一次不同对比度的复核。
        if obs.controls.contains(where: { $0.confidence < layout.minConfidence && controls.contains($0.text) }) {
            let buttonArea = page == .waypoint ? CGRect(x: 0.63, y: 0.79, width: 0.36, height: 0.20) : controlArea
            let reread = try Detector.read(image, in: buttonArea, vocabulary: controls, inverted: true)
            obs.controls = confirmedControls(obs.controls, secondRead: reread, threshold: layout.minConfidence)
        }
        return obs
    }

    static func confirmedControls(_ initial: [Label], secondRead: [Label], threshold: Double,
                                  allowed: [String] = controls) -> [Label] {
        initial.map { original in
            guard original.confidence < threshold && allowed.contains(original.text) else { return original }
            let same = secondRead.filter { other in
                other.text == original.text && other.confidence >= threshold &&
                    original.rect.contains(other.rect.middle) && other.rect.contains(original.rect.middle)
            }
            return same.count == 1 ? same[0] : original
        }
    }

    static func decide(_ obs: Observation, settings: Settings, layout: Layout) -> Analysis {
        func stop(_ why: String) -> Analysis { Analysis(observation: obs, action: nil, reason: why) }
        let flags = settings.basics
        let extra = obs.page == .rewards && flags.dismissRewards && (settings.tools.claimAll || settings.tools.dailyReward)
        if obs.page == .mapList {
            guard flags.teleport, flags.selectTeleportPoint, !obs.hasWorldAnchor, !obs.hasDialogueAnchor,
                  !obs.hasIntertitle, obs.controls.isEmpty,
                  let row = CloudMap.topChoice(obs.mapChoices, threshold: layout.minConfidence)
            else { return stop("等待手动选择传送目标") }
            return Analysis(observation: obs,
                            action: Suggestion(.selectWaypoint, label: row.text, point: row.rect.middle, rect: row.rect),
                            reason: "选择列表中最靠上的可传送目标")
        }
        guard let page = obs.page, !obs.hasWorldAnchor, !obs.hasDialogueAnchor, !obs.hasIntertitle,
              (page == .waypoint && flags.teleport && obs.verifiedMapPanel) ||
              identify(obs.pageLabels, options: flags, threshold: layout.minConfidence,extraReward:extra) == page else {
            return stop("未确认当前页面")
        }
        if (obs.pageLabels + obs.controls).contains(where: { Detector.containsAny($0.text, prohibited) }) {
            return stop("页面有确认或消耗提示，等待手动操作")
        }
        var hits = [Suggestion]()
        for button in obs.controls where button.confidence >= layout.minConfidence {
            let title = Detector.clean(button.text)
            let pt = button.rect.middle
            guard footer.contains(pt), (0.012...0.095).contains(button.rect.height) else { continue }
            let kind: ActionKind
            switch page {
            case .waypoint where flags.teleport && title == "传送" && mapFooter.contains(pt) && pt.x >= 0.64:
                kind = .teleport
            case .mail where flags.mail && title == "全部领取" && pt.x < 0.52:
                kind = .mail
            case .battlePass where flags.battlePass && ["一键领取", "全部领取"].contains(title) && pt.x >= 0.60:
                kind = .battlePass
            case .expedition where flags.expeditions && ["全部领取", "一键领取"].contains(title) && pt.x < 0.52:
                kind = .expedition
            case .expedition, .rewards:
                if settings.permitsRepeatExpedition && ["再次派遣", "重新派遣"].contains(title)
                    && (0.45...0.88).contains(pt.x) {
                    kind = .redispatch
                } else if page == .rewards && flags.dismissRewards
                            && ["点击空白区域继续", "点击空白处继续", "点击空白处关闭"].contains(title)
                            && (0.30...0.70).contains(pt.x) {
                    kind = .dismissReward
                } else {
                    continue
                }
            default: continue
            }
            hits.append(Suggestion(kind, label: title, point: pt, rect: button.rect))
        }
        // 领取结算界面可能同时显示空白关闭说明，若用户选择再派遣，优先保留再派遣。
        if hits.contains(where: { $0.kind == .redispatch }) {
            hits.removeAll { $0.kind == .dismissReward }
        }
        guard hits.count == 1, let hit = hits.first else {
            return stop(hits.isEmpty ? "未找到可点击的目标按钮" : "发现多个按钮，等待手动选择")
        }
        return Analysis(observation: obs, action: hit, reason: "页面标题和按钮已同时确认")
    }
}
