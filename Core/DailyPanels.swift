import CoreGraphics
import Foundation

/// Extra panels never match on a generic confirmation button alone.
/// All screen coordinates below are normalized to the current full-screen game image.
enum DailyPanels {
    static let forbidden = [
        "购买", "消费", "充值", "兑换", "支付", "删除", "分解", "合成", "使用原石", "刷新体力",
        "购买次数", "消耗树脂", "消耗原石", "开通", "创世结晶", "复苏", "自选", "随机获得", "祈愿",
    ]
    static let bookTitles = ["书籍", "阅读", "教程", "新手指引", "初次见面", "角色介绍", "道具详情", "物品详情", "新道具"]
    static let materialTitles = ["交付物品", "提交物品", "任务交付", "选择交付物品", "放入物品", "选择物品"]
    static let foodTitles = ["食物", "背包", "背包-食物", "食物详情", "使用食物"]
    static let cookTitles = ["烹饪", "手动烹饪", "正在烹饪"]
    static let interactionWords = [
        "全部领取", "一键领取", "领取", "领取奖励", "邮件", "选择角色", "派遣", "开始派遣",
        "交付", "提交", "放入", "停止", "结束", "完成烹饪", "关闭", "使用", "使用食物",
    ]
    static let foot = CGRect(x: 0.06, y: 0.66, width: 0.88, height: 0.33)
    static let header = CGRect(x: 0.01, y: 0.008, width: 0.98, height: 0.29)
    static let right = CGRect(x: 0.525, y: 0.07, width: 0.46, height: 0.64)

    static func scan(
        gray: GrayScreen, image: CGImage, settings: Settings, context: ScanContext,
        layout: Layout, afterClaim: Bool, detail: () throws -> CGImage
    ) throws -> Analysis? {
        let f = settings.tools
        let book = f.closePages && context.recentDialogue
        let inbox = settings.opensMail && context.preceding == .openMenu
        let pot = settings.placesPot && !context.potUsed &&
            context.preceding.map(SereniteaPot.bagActions.contains) == true
        let meal = f.foodEnabled && context.foodReady
        let gauge = f.cook ? try ScreenColor(image, width: gray.width).cookingBand() : nil
        if let gauge, let saved = context.cookLock, saved.matches(gray) {
            var obs = Observation()
            obs.gauge = gauge
            obs.cookLock = saved
            return .task(obs, .cook, saved.control, "火候与停止按钮持续匹配")
        }
        guard book || inbox || pot || meal || f.materialEnabled || f.claimAll || settings.plansExpeditions || gauge != nil
        else { return nil }
        guard gray.hasEdges(in: header) || gray.hasEdges(in: foot) else { return nil }
        let sharp = try detail()
        var menuWords = interactionWords + f.turnInItems + f.members + [f.foodName].filter { !$0.isEmpty }
        if pot { menuWords += SereniteaPot.vocabulary }
        var words = try Detector.read(sharp, in: CGRect(x: 0, y: 0, width: 1, height: 1), vocabulary: menuWords)
        // The two-character claim and delivery buttons are easily lost when the entire
        // panel is reduced. Only promote an identical high-confidence reading at the same spot.
        for low in words.filter({ $0.confidence < layout.minConfidence && menuWords.contains($0.text) }).prefix(2) {
            let crop = low.rect.insetBy(dx: -0.036, dy: -0.013).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
            let other = try Detector.read(sharp, in: crop, vocabulary: menuWords, verifyButton: true)
            guard other.count == 1 else { continue }
            words = PageActions.confirmedControls(
                words, secondRead: other, threshold: layout.minConfidence, allowed: menuWords)
        }
        // Share this frame's OCR with the existing reward recognizer. All authorization,
        // title/position and button checks still run before a suggested tap is returned.
        if afterClaim && (settings.basics.dismissRewards || settings.permitsRepeatExpedition) {
            let titles = words.filter { PageActions.rewardHeader.contains($0.rect.middle) }
            let extra = settings.tools.claimAll || settings.tools.dailyReward
            if PageActions.identify(
                titles, options: settings.basics, threshold: layout.minConfidence, extraReward: extra) == .rewards
            {
                var reward = Observation()
                reward.page = .rewards
                reward.pageLabels = titles
                reward.controls = words.filter { PageActions.footer.contains($0.rect.middle) }
                let result = PageActions.decide(reward, settings: settings, layout: layout)
                if result.action != nil { return result }
            }
        }
        var icons: [ControlRole: Label] = [:]
        for mark in f.learned where ![.claimGift,.liftRod,.fishingHUD].contains(mark.role) {
            let name = mark.role == .foodIcon ? f.foodName : ""
            if let button = mark.match(gray, item: name) { icons[mark.role] = button }
        }
        if book && icons[.book] == nil { icons[.book] = gray.closeCross() }
        if inbox && icons[.mail] == nil { icons[.mail] = gray.mailEnvelope() }
        let gifts = GiftLocation.find(in: gray, words: words, settings: settings,
                                      context: context, layout: layout)
        guard
            let result = decide(words, settings: settings, context: context, icons: icons,
                                gauge: gauge, gifts: gifts, layout: layout)
        else {
            return nil
        }
        if result.action?.kind == .cook, let action = result.action, let title = result.observation.pageLabels.first {
            var obs = result.observation
            let button = Label(action.label, 1, action.rect)
            obs.cookLock = CookLock(gray, title: title, control: button)
            return Analysis(observation: obs, action: action, reason: result.reason)
        }
        return result
    }

    static func decide(
        _ raw: [Label], settings: Settings, context: ScanContext = ScanContext(),
        icons: [ControlRole: Label] = [:], gauge: CookSample? = nil, gifts: [Label] = [],
        layout: Layout = .standard
    ) -> Analysis? {
        let f = settings.tools
        if let pot = SereniteaPot.inventory(raw, icons: icons, settings: settings, context: context, layout: layout) {
            return pot
        }
        let readable = raw.filter { $0.confidence >= layout.minConfidence && !$0.text.isEmpty }
        func matches(_ names: [String], _ region: CGRect) -> [Label] {
            readable.filter {
                names.contains(Detector.clean($0.text)) && region.contains($0.rect.middle)
                    && (0.009...0.108).contains($0.rect.height)
            }
        }
        func unique(_ names: [String], _ region: CGRect) -> Label? {
            let items = matches(names, region)
            return items.count == 1 ? items.first : nil
        }
        func stop(_ text: String) -> Analysis {
            var info = Observation()
            #if targetEnvironment(simulator)
                if settings.region == .fixture { info.pageLabels = raw }
            #endif
            return Analysis(observation: info, action: nil, reason: text)
        }
        func dangerous(_ words: [String]) -> Bool {
            raw.contains { Detector.containsAny($0.text, words) }
        }
        let blocked = dangerous(forbidden)
        let whole = CGRect(x: 0.02, y: 0.015, width: 0.96, height: 0.965)
        func action(_ kind: ActionKind, _ title: Label, _ target: Label, _ why: String, id: String? = nil) -> Analysis {
            guard !blocked, title != target, !title.rect.intersects(target.rect),
                whole.contains(target.rect.middle), !Detector.containsAny(target.text, forbidden),
                target.confidence >= layout.minConfidence
            else { return stop("页面含风险提示或目标重叠，等待手动操作") }
            var obs = Observation()
            obs.pageLabels = [title]
            obs.controls = [target]
            if kind == .cook { obs.gauge = gauge }
            return .task(obs, kind, target, why, identity: id)
        }

        if f.cook, gauge != nil, let title = unique(cookTitles, header) {
            guard !dangerous(["自动烹饪", "消耗", "制作数量", "开始烹饪"]),
                let button = unique(["停止", "结束", "完成烹饪", "结束烹饪"], foot) ?? icons[.cook]
            else { return stop("等待手动烹饪停止键") }
            return action(.cook, title, button, "检测到手动烹饪火候条")
        }
        if f.materialEnabled, let title = unique(materialTitles, header) {
            let names = f.turnInItems.map(Detector.clean).filter { $0.count >= 2 }
            let candidates = matches(names, CGRect(x: 0.05, y: 0.12, width: 0.90, height: 0.65))
            guard !blocked, !dangerous(["任选", "不可逆", "珍贵", "五星", "稀有", "不足", "锁定", "多选", "选择数量", "摩拉", "原石", "树脂"]),
                candidates.count == 1, let item = candidates.first,
                !Detector.containsAny(item.text, layout.sensitiveTerms),
                !raw.contains(where: { quantityConflict($0.text) })
            else { return stop("仅自动交付一件名单内物品，当前内容未确认") }
            let name = Detector.clean(item.text)
            if let submit = unique(["交付", "提交", "确认交付"], foot),
                context.preceding == .placeMaterial, context.subject == name
            {
                guard unique(["1/1", "已放入1/1", "已选择1/1"], whole) != nil else { return stop("交付前需要核对 1/1") }
                return action(.submitMaterial, title, submit, "本轮已放入 \(name) 并核实数量", id: name)
            }
            if let put = unique(["放入", "放入物品"], foot) {
                guard context.preceding == .selectMaterial && context.subject == name,
                    unique(["1", "×1", "x1", "1/1", "数量1"], whole) != nil
                else { return stop("等待核实所选物品及单件数量") }
                return action(.placeMaterial, title, put, "放入本轮选择的 \(name)", id: name)
            }
            guard context.preceding != .placeMaterial && context.preceding != .selectMaterial,
                !matches(["选择物品", "请选择", "选择", "添加", "0/1"], whole).isEmpty
            else { return stop("等待物品选择结果") }
            return action(.selectMaterial, title, icons[.material] ?? item, "选择唯一允许的任务物品 \(name)", id: name)
        }
        if settings.opensMail, context.preceding == .openMenu {
            let profile = readable.filter {
                $0.rect.midX < 0.56 && $0.rect.midY < 0.80
                    && Detector.containsAny($0.text, ["冒险等阶", "世界等级", "冒险阅历", "生日", "编辑资料", "名片", "队伍配置"])
            }
            if profile.count >= 2, let title = profile.first {
                guard let icon = unique(["邮件", "邮箱"], ControlRole.mail.region) ?? icons[.mail] else {
                    return stop("派蒙菜单已打开，未识别到信封，可在附加图标中标记")
                }
                return action(.openMail, title, icon, "本轮派蒙菜单和邮件入口均已确认")
            }
        }
        // A category and the backpack title can both be visible. Reject two competing
        // category headers, but do not treat a single backpack breadcrumb as a duplicate.
        let foodHeadings = matches(foodTitles.filter { $0 != "背包" }, header)
        let foodTitle =
            foodHeadings.isEmpty ? unique(["背包"], header) : (foodHeadings.count == 1 ? foodHeadings.first : nil)
        if f.foodEnabled && context.foodReady, let title = foodTitle {
            guard !blocked,
                !dangerous(["复活", "复苏", "饱腹", "使用数量", "选择数量", "批量", "加工", "制作数量", "已达上限", "摧毁", "确认", "确定", "选择角色"])
            else {
                return stop("不自动确认数量、复活或替换效果")
            }
            let name = f.foodName
            guard !Detector.containsAny(name, layout.sensitiveTerms) else { return stop("目标食物名称需人工确认") }
            let detail = unique([name], right)
            if let detail, let use = unique(["使用", "使用食物"], foot) {
                guard detail.rect.minY < 0.58,
                    !raw.contains(where: { quantityConflict($0.text) && ($0.rect.midY > 0.65 || $0.rect.midX > 0.55) })
                else {
                    return stop("等待食物名称和用量确认")
                }
                return action(.useFood, title, use, "已核对背包中指定的食物 \(name)", id: name)
            }
            let grid = CGRect(x: 0.02, y: 0.15, width: 0.60, height: 0.66)
            if let food = unique([name], grid) ?? icons[.foodIcon], context.preceding != .selectFood {
                return action(.selectFood, title, food, "选择指定食物，尚未使用", id: name)
            }
            if context.preceding == .openBag, let icon = icons[.foodTab] {
                return action(.foodTab, title, icon, "匹配已标记的食物分类", id: name)
            }
            return stop("等待背包内显示指定食物名称及使用按钮")
        }
        if settings.plansExpeditions, let title = unique(["探索派遣", "角色选择", "选择角色", "选择派遣角色", "派遣时间"], header) {
            guard !blocked else { return stop("当前派遣页面存在风险提示") }
            if !matches(["一键领取", "全部领取"], foot).isEmpty { return nil }
            let hours = String(f.expeditionHours)
            let periods = [hours + "小时", hours + "h", hours + "H"]
            let expectedTime = unique(periods, whole)
            let people = f.members.map(Detector.clean).filter { !$0.isEmpty }
            if context.preceding == .member {
                guard let send = unique(["派遣", "开始派遣", "确认派遣"], foot), expectedTime != nil,
                    matches(people, whole).count == 1, unique([context.subject], whole) != nil
                else { return stop("请核对派遣角色和时长") }
                return action(.sendExpedition, title, send, "已确认本轮角色和 \(hours) 小时", id: context.subject)
            }
            if ["角色选择", "选择角色", "选择派遣角色"].contains(Detector.clean(title.text)) {
                guard [.expeditionSlot, .duration].contains(context.preceding) else {
                    return stop("请先选择已配置的派遣时间")
                }
                for name in people where !context.blockedMembers.contains(name) {
                    let found = matches([name], whole)
                    if found.count > 1 { return stop("同名派遣角色有多项") }
                    guard let person = found.first else { continue }
                    if raw.contains(where: {
                        abs($0.rect.midY - person.rect.midY) < 0.045
                            && Detector.containsAny($0.text, ["派遣中", "已派遣", "不可用", "探索中"])
                    }) {
                        continue
                    }
                    return action(.member, title, person, "选择优先名单中的空闲角色", id: name)
                }
                return stop("没有确认到配置中的空闲角色")
            }
            guard let time = expectedTime else { return stop("未确认配置的派遣时长") }
            if context.preceding == .duration {
                if let pick = unique(["选择角色", "选择派遣角色"], whole) {
                    return action(.expeditionSlot, title, pick, "打开派遣角色列表", id: hours)
                }
                return stop("等待已选时长的角色列表")
            }
            guard context.preceding != .expeditionSlot, context.preceding != .sendExpedition else {
                return stop("等待派遣页面更新")
            }
            return action(.duration, title, time, "选择 \(hours) 小时的派遣时长", id: hours)
        }
        if f.closePages, context.recentDialogue, let title = unique(bookTitles, header) {
            guard !dangerous(["提交", "确认", "领取", "放入", "选择", "同意", "使用", "购买", "删除"]) else {
                return stop("弹窗包含交互选项，等待手动选择")
            }
            if let close = unique(["点击空白区域继续", "点击空白处继续", "点击空白处关闭", "关闭", "返回"], foot) ?? icons[.book] {
                return action(.closePage, title, close, "近期剧情中的书页或信息弹窗")
            }
            return stop("信息弹窗未确认关闭按钮")
        }
        if f.claimAll {
            let pages = DailyOptions.rewardPages + f.otherRewardPages.map(Detector.clean).filter { $0.count >= 2 }
            guard let title = unique(pages, header) else { return nil }
            guard !blocked, !dangerous(["消耗", "开通", "商店", "充值", "选择奖励", "领取条件", "兑换", "确认", "限购", "付费", "需购买"]) else {
                return stop("本页含有付费、自选或其他确认，等待手动领取")
            }
            let all = matches(["一键领取", "全部领取"], foot)
            if all.count > 1 { return stop("有多个全部领取按钮") }
            let single = matches(["领取", "领取奖励"], CGRect(x: 0.49, y: 0.20, width: 0.49, height: 0.765)).sorted {
                $0.rect.midY < $1.rect.midY
            }
            if let button = all.first ?? single.first {
                if all.isEmpty && single.dropFirst().contains(where: { abs($0.rect.midY - button.rect.midY) < 0.025 }) {
                    return stop("同一行有多个领取选项")
                }
                return action(.rewardButton, title, button, "核实奖励页面和领取按钮", id: Detector.clean(title.text) + button.text)
            }
            if f.claimGifts, let gift = gifts.first, gift.confidence >= GiftLocation.minimumScore,
               f.giftPages.contains(title.text), ControlRole.claimGift.region.contains(gift.rect.middle),
               !raw.contains(where: { ["领取","领取奖励","一键领取","全部领取"].contains($0.text) }),
               !dangerous(["获得条件", "购买", "花费", "选择", "锁定", "解锁", "未达成", "充值", "通行证"]),
               !gifts.dropFirst().contains(where: { abs($0.rect.midY - gift.rect.midY) < 0.035 }) {
                return action(.claimGift, title, gift, "已核对奖励页标题与本页学习的礼物图标", id: title.text)
            }
            return stop("奖励页没有可识别的领取按钮")
        }
        return nil
    }

    static func quantityConflict(_ value: String) -> Bool {
        let t = Detector.clean(value)
        let numbers = t.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        return (t.contains("/") || t.hasPrefix("×") || t.hasPrefix("x") || t.contains("数量"))
            && numbers.contains(where: { $0 > 1 })
    }
}
