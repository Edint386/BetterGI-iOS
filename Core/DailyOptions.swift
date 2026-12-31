import CoreGraphics
import Foundation

public enum LootMode: String, Codable, CaseIterable, Sendable {
    case allow, exclude, quick, batch
    var usesFastRows: Bool { self == .quick || self == .batch }
    public var title: String {
        switch self {
        case .allow: "白名单"
        case .exclude: "黑名单"
        case .quick: "极速拾取"
        case .batch: "全拾取"
        }
    }
}

public struct DailyOptions: Codable, Sendable {
    public var lootMode: LootMode = .allow
    // Optional storage lets 0.6.0 preferences decode with the normal relative offset.
    private var batchHeight: PickupHeight?
    public var pickupHeight: PickupHeight {
        get { batchHeight ?? .normal }
        set { batchHeight = newValue }
    }
    public var fuzzyLoot = false
    public var personalOverrides = false
    public var extraInteractions = false
    public var interactions = ["挖掘", "采集", "拾取"]
    public var walkToChest = false
    public var dailyReward = false
    public var claimAll = false
    public var otherRewardPages: [String] = []
    public var openMail = false
    public var openPass = false
    public var closePages = false
    public var turnIn = false
    public var turnInItems: [String] = []
    public var waitForSpeech = false
    public var hangout = false
    public var skipHangout = false
    public var actor = ""
    public var ending = ""
    public var routeWords: [String] = []
    public var customExpedition = false
    public var expeditionHours = 20
    public var members: [String] = []
    public var autoFood = false
    public var food = ""
    public var openBag = false
    public var foodMinutes = 15
    public var lowHealth = false
    public var recoverySeconds = 30
    public var cook = false
    public var cooldowns = false
    private var potDirection: PotDirection?
    private var placeFromBag: Bool?
    private var fishingBite: Bool?
    private var giftIcons: Bool?
    public var claimGifts: Bool {
        get { giftIcons ?? false }
        set { giftIcons = newValue }
    }
    public var giftPages: [String] {
        var seen = Set<String>()
        return (Self.rewardPages + otherRewardPages).map(Detector.clean).filter {
            (2...30).contains($0.count) && seen.insert($0).inserted
        }
    }
    public var autoHook: Bool {
        get { fishingBite ?? false }
        set { fishingBite = newValue }
    }
    public var pot: PotDirection {
        get { potDirection ?? .off }
        set { potDirection = newValue }
    }
    public var placePot: Bool {
        get { placeFromBag ?? false }
        set { placeFromBag = newValue }
    }
    public var learned: [ControlMark] = []

    public init() {}

    public static let durations = [4, 8, 12, 20]
    public static let rewardPages = ["活动一览", "活动详情", "活动奖励", "任务奖励", "成就", "每日任务", "冒险之证", "见闻", "冒险手册", "探索奖励"]
    public static let optionRoutes: [String: [String: [String]]] = {
        guard let url = Bundle.module.url(forResource: "Hangouts", withExtension: "json"),
            let data = try? Data(contentsOf: url)
        else { return [:] }
        return (try? JSONDecoder().decode([String: [String: [String]]].self, from: data)) ?? [:]
    }()
    public var selectedWords: [String] {
        routeWords + (Self.optionRoutes[actor]?[ending] ?? [])
    }
    public var foodName: String { Detector.clean(food) }
    var foodEnabled: Bool { autoFood && (2...22).contains(foodName.count) }
    var materialEnabled: Bool { turnIn && turnInItems.contains { Detector.clean($0).count >= 2 } }
    var tripEnabled: Bool {
        customExpedition && Self.durations.contains(expeditionHours)
            && members.contains { Detector.clean($0).count >= 1 }
    }

    public mutating func save(_ mark: ControlMark) {
        learned.removeAll { $0.role == mark.role && $0.supports(mark.aspect) &&
            (mark.role != .claimGift || $0.item == mark.item) }
        learned.append(mark)
    }

    public var names: [String] {
        var values: [String] = []
        if dailyReward { values.append("每日委托") }
        if claimAll { values.append("页面领奖") }
        if extraInteractions { values.append("额外交互") }
        if closePages { values.append("剧情弹窗") }
        if materialEnabled { values.append("物品交付") }
        if hangout { values.append("邀约") }
        if waitForSpeech { values.append("等待语音") }
        if walkToChest { values.append("靠近宝箱") }
        if foodEnabled { values.append("食物") }
        if lowHealth { values.append("营养袋") }
        if cook { values.append("烹饪") }
        if cooldowns { values.append("冷却显示") }
        if pot != .off { values.append(pot.title + "尘歌壶") }
        if autoHook { values.append("上钩提竿") }
        return values
    }
}

extension Settings {
    public var opensMail: Bool { basics.mail && tools.openMail }
    public var opensPass: Bool { basics.battlePass && tools.openPass }
    public var plansExpeditions: Bool { basics.expeditions && tools.tripEnabled }
    public var permitsRepeatExpedition: Bool { basics.expeditions && basics.redispatch && !tools.customExpedition }
    public var scansDailyPanels: Bool {
        tools.claimAll || tools.closePages || tools.materialEnabled || tools.foodEnabled || tools.cook
            || plansExpeditions || opensMail || tools.dailyReward || placesPot
    }
    public var needsQuickEntry: Bool {
        opensMail || opensPass || (tools.foodEnabled && tools.openBag)
    }
    public var hasIndependentTools: Bool {
        tools.dailyReward || tools.claimAll || tools.materialEnabled || tools.foodEnabled || tools.cook || tools.autoHook
    }
    public var needsWorldTools: Bool {
        tools.extraInteractions || tools.cooldowns || tools.lowHealth || (basics.chests && tools.walkToChest)
            || needsQuickEntry || tools.pot != .off
    }
}

/// A learned icon is useful for layouts for which the game displays no button text.
/// The app stores a 20x20 gray patch and a relative point, never the original picture.
public enum ControlRole: String, Codable, CaseIterable, Sendable {
    case mail, foodTab, foodIcon, material, book, cook, recovery, gadgets, potItem
    case fishingHUD, liftRod, claimGift
    public var title: String {
        switch self {
        case .mail: "派蒙菜单的邮件图标"
        case .foodTab: "背包的食物分类"
        case .foodIcon: "指定食物图标"
        case .material: "交付物品的选择格"
        case .book: "书页关闭图标"
        case .cook: "手动烹饪停止键"
        case .recovery: "便携营养袋的回血图标"
        case .gadgets: "背包的小道具分类"
        case .potItem: "小道具中的尘歌壶"
        case .fishingHUD: "钓鱼界面固定标志"
        case .liftRod: "上钩时的提竿按钮"
        case .claimGift: "免费奖励页的可领取礼物"
        }
    }
    public var region: CGRect {
        switch self {
        case .mail: CGRect(x: 0.005, y: 0.10, width: 0.20, height: 0.87)
        case .foodTab: CGRect(x: 0.11, y: 0.012, width: 0.77, height: 0.22)
        case .foodIcon: CGRect(x: 0.02, y: 0.12, width: 0.64, height: 0.72)
        case .material: CGRect(x: 0.18, y: 0.16, width: 0.64, height: 0.58)
        case .book: CGRect(x: 0.79, y: 0.005, width: 0.208, height: 0.18)
        case .cook: CGRect(x: 0.25, y: 0.69, width: 0.66, height: 0.29)
        case .recovery: CGRect(x: 0.265, y: 0.824, width: 0.114, height: 0.143)
        case .gadgets: CGRect(x: 0.085, y: 0.01, width: 0.82, height: 0.155)
        case .potItem: SereniteaPot.grid
        case .fishingHUD: CGRect(x: 0.006, y: 0.006, width: 0.988, height: 0.20)
        case .liftRod: CGRect(x: 0.62, y: 0.52, width: 0.365, height: 0.45)
        case .claimGift: CGRect(x: 0.51, y: 0.215, width: 0.45, height: 0.705)
        }
    }
}

public struct ControlMark: Codable, Sendable {
    public let role: ControlRole
    public let center: CGPoint
    public let aspect: Double
    let pixels: [UInt8]
    let item: String
    public var boundPage: String? { role == .claimGift ? item : nil }

    public init(role: ControlRole, center: CGPoint, image: CGImage, item: String = "") throws {
        let g = try GrayScreen(image)
        let col = Int((CGFloat(g.width) * center.x).rounded())
        let row = Int((CGFloat(g.height) * center.y).rounded())
        guard role.region.contains(center), col >= 10, row >= 10, col + 10 <= g.width, row + 10 <= g.height else {
            throw TouchError.outsideArea
        }
        var patch: [UInt8] = []
        for y in row - 10..<row + 10 {
            let i = y * g.width + col - 10
            patch.append(contentsOf: g.data[i..<i + 20])
        }
        guard g.score(patch, x: col, y: row, tolerance: 0) > 0.95 else { throw TouchError.flatPatch }
        self.role = role
        self.center = center
        aspect = Double(image.width) / Double(image.height)
        pixels = patch
        self.item = Detector.clean(item)
    }

    func supports(_ ratio: Double) -> Bool { abs(aspect - ratio) < 0.012 }

    func match(_ g: GrayScreen, item: String) -> Label? {
        guard pixels.count == 400, supports(Double(g.width) / Double(g.height)), role.region.contains(center),
            self.item == Detector.clean(item)
        else { return nil }
        let x = Int((Double(g.width) * center.x).rounded())
        let y = Int((Double(g.height) * center.y).rounded())
        let m = g.bestMatch(pixels, x: x, y: y, tolerance: 5)
        guard m.score >= 0.86 else { return nil }
        return Label(role.title, min(1, Double(m.score)), g.normalized(x: m.x, y: m.y, columns: 20, lines: 20))
    }
}
