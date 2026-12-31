import Foundation
import CoreGraphics

public enum TouchError: LocalizedError {
    case invalidImage, portrait, invalidGeometry, flatPatch, outsideArea, unsupportedAspect

    public var errorDescription: String? {
        switch self {
        case .invalidImage: "无法读取截图，请使用未裁剪的游戏截图。"
        case .portrait: "请使用横屏触控画面。"
        case .invalidGeometry: "截图和触屏比例不同，已暂停。请关闭分屏并重新标定。"
        case .flatPatch: "这块区域没有明显的图标，请点在图标中心。"
        case .outsideArea: "请在高亮识别区域内标记。"
        case .unsupportedAspect: "画面比例和标定时不同，请重新标定。"
        }
    }
}

public struct Layout: Decodable, Sendable {
    public var pickup, dialogueHeader, dialogueText, optionList, advance: [Double]
    public var anchorHeight, anchorThreshold, minConfidence: Double
    public var stableFrames, maxTapsPerTarget: Int
    public var maxAge, maxFrameGap, pickupCooldown, advanceCooldown, intertitleCooldown, optionCooldown: Double
    public var sensitiveTerms, playbackTerms, defaultItems: [String]
    public var chestNames, excludedInteractions, commonMaterials: [String]

    public static let standard: Layout = {
        let url = Bundle.module.url(forResource: "TouchLayout", withExtension: "json")!
        return try! JSONDecoder().decode(Layout.self, from: Data(contentsOf: url))
    }()

    public var advancePoint: CGPoint { CGPoint(x: advance[0], y: advance[1]) }

    public func area(_ role: AnchorRole) -> CGRect {
        switch role {
        case .world: return CGRect(x: 0.01, y: 0, width: 0.26, height: 0.26)
        case .dialogue: return rect(dialogueHeader)
        case .choice: return rect(optionList)
        }
    }

    public func rect(_ v: [Double]) -> CGRect {
        CGRect(x: v[0], y: v[1], width: v[2], height: v[3])
    }
}

public enum Region: String, CaseIterable, Codable, Sendable {
    #if targetEnvironment(simulator)
    case fixture = "com.edint.BetterGITouch.Sample"
    #endif
    case china = "com.miHoYo.Yuanshen"
    case global = "com.miHoYo.GenshinImpact"
    case chinaCloud = "com.miHoYo.cloudgames.ys"
    case globalCloud = "com.hoyoverse.cloudgames.GenshinImpact"
    public var label: String {
        switch self {
        case .china: "国服"
        case .chinaCloud: "云·原神"
        case .global: "国际服"
        case .globalCloud: "国际云版"
        #if targetEnvironment(simulator)
        case .fixture: "联调"
        #endif
        }
    }
}

public enum AnchorRole: String, CaseIterable, Codable, Sendable {
    case world, dialogue, choice

    public var title: String {
        switch self {
        case .world: "大世界"
        case .dialogue: "剧情"
        case .choice: "选项"
        }
    }
    public var hint: String {
        switch self {
        case .world: "点左上角固定的菜单图标。不要选择小地图中的场景。"
        case .dialogue: "点左上角播放控件或隐藏界面图标，避开字幕。"
        case .choice: "点右侧选项开头的气泡图标。只会尝试普通对白。"
        }
    }
}

public struct Settings: Codable, Sendable {
    public var region = Region.china
    public var innerScreenPreset = true
    public var pickupEnabled = true
    public var dialogueEnabled = true
    public var choiceEnabled = false
    public var allowedItems = Layout.standard.defaultItems
    public var anchors: [AnchorRole: Anchor] = [:]
    // 旧版每种图标只保存最近一次的标记。不同画幅的其它标记在此保留。
    var otherAnchors: [Anchor]?
    var cloudWorldEnabled: Bool?
    var betterGIDropsEnabled: Bool?
    public var seconds = 60
    private var dailyTools: DailyOptions?
    public var tools: DailyOptions {
        get { dailyTools ?? DailyOptions() }
        set { dailyTools = newValue }
    }

    // 0.1.x 存档没有这个可选键。升级后保留原有开关、标记和白名单。
    private var additional: BasicOptions?
    public var basics: BasicOptions {
        get { additional ?? BasicOptions() }
        set { additional = newValue }
    }

    /// 分支文字往往很小。开启选择时保留完整内屏行，不降低 OCR 置信度门槛。
    public var livePixelLimit: Int { dialogueEnabled && (choiceEnabled || tools.hangout) ? 3200 : 1600 }

    public init() {}
}

public struct TouchSpace: Equatable, Sendable {
    public let pixels, points: CGSize
    public let revision: UInt64

    public init(pixels: CGSize, points: CGSize, revision: UInt64) throws {
        guard pixels.width > pixels.height, points.width > points.height else { throw TouchError.portrait }
        guard points.height > 0, pixels.height > 0,
              abs((pixels.width / pixels.height) / (points.width / points.height) - 1) < 0.015 else {
            throw TouchError.invalidGeometry
        }
        self.pixels = pixels
        self.points = points
        self.revision = revision
    }

    // Poki 的 touch 接口接收当前横屏方向下的逻辑点。底层会应用 toFixed，不要再次旋转。
    public func touch(_ relative: CGPoint) throws -> CGPoint {
        guard (0.02...0.98).contains(relative.x), (0.02...0.98).contains(relative.y) else {
            throw TouchError.outsideArea
        }
        return CGPoint(x: relative.x * points.width, y: relative.y * points.height)
    }
}

public extension CGRect {
    func scaled(to size: CGSize) -> CGRect {
        CGRect(x: minX * size.width, y: minY * size.height,
               width: width * size.width, height: height * size.height)
    }
    var middle: CGPoint { CGPoint(x: midX, y: midY) }
}
