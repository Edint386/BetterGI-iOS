import CoreGraphics
import Foundation
import ImageIO
import Vision

/// Vision can propagate lower-level TextRecognition/Core ML errors with a different NSError domain.
/// Classify only the recognition call, without exposing the image, text or underlying error payload.
public struct TextRecognitionFailure: LocalizedError, Sendable {
    public let code: Int
    public init(code: Int) { self.code = code }
    public var errorDescription: String? { "暂时无法识别本帧文字（\(code)）" }

    static func perform(_ request: () throws -> Void) throws {
        do { try request() }
        catch { throw Self(code: (error as NSError).code) }
    }
}

public struct Label: Equatable, Sendable {
    public let text: String
    public let confidence: Double
    public let rect: CGRect

    public init(_ text: String, _ confidence: Double, _ rect: CGRect) {
        self.text = text
        self.confidence = confidence
        self.rect = rect
    }
}

public struct Observation: Sendable {
    public var items: [Label] = []
    public var header: [Label] = []
    public var dialogue: [Label] = []
    public var options: [Label] = []
    public var hasWorldAnchor = false
    public var hasDialogueAnchor = false
    public var hasIntertitle = false
    public var markedOptions: [Label] = []
    var highlightedOptions: [Label] = []
    public var page: GamePage?
    var mapChoices = [MapChoice]()
    var verifiedMapPanel = false
    var verifiedWorldRows = [Label]()
    var verifiedWaypoint = false
    var guildMenu = false
    var guildEntry: Label?
    var commissionEntry: Label?
    var potRow: Label?
    var fishingIdle = false
    var hangoutChoices = false
    var visibleDrops = [Label]()
    var immediateLoot = [Label]()
    var interactionIconVisible = false
    var pickupStack: PickupStack?
    var taskProof: Suggestion?
    var gauge: CookSample?
    var cookLock: CookLock?
    var cooldowns: SkillReading?
    public var skillReading: SkillReading? { cooldowns }
    public var pageLabels: [Label] = []
    public var controls: [Label] = []

    public init() {}
}

public enum ActionKind: String, Codable, Sendable {
    case pickup, pickupAll, advance, intertitle, choose, chest, investigate
    case selectWaypoint, teleport, mail, battlePass, openExpedition, expedition, redispatch, dismissReward
    case daily, interact, walkChest, openMenu, openMail, openPass, openBag, rewardButton
    case closePage, selectMaterial, placeMaterial, submitMaterial
    case duration, expeditionSlot, member, sendExpedition
    case foodTab, selectFood, useFood, recovery, cook, hangoutSkip
    case openPotBag, gadgetsTab, selectPot, placePot, potTravel
    case liftRod
    case claimGift

    var isPageAction: Bool {
        switch self {
        case .pickup, .advance, .intertitle, .choose, .chest, .investigate: false
        default: true
        }
    }

    public var title: String {
        switch self {
        case .pickup: "拾取"
        case .pickupAll: "全拾取"
        case .advance: "推进剧情"
        case .intertitle: "黑幕继续"
        case .choose: "选择对白"
        case .chest: "开启宝箱"
        case .investigate: "调查"
        case .selectWaypoint: "选择传送点"
        case .teleport: "快速传送"
        case .mail: "领取邮件附件"
        case .battlePass: "领取纪行奖励"
        case .openExpedition: "进入探索派遣"
        case .expedition: "领取派遣奖励"
        case .redispatch: "再次派遣"
        case .dismissReward: "收起奖励"
        case .daily: "领取每日委托奖励"
        case .interact: "额外交互"
        case .walkChest: "靠近宝箱"
        case .openMenu: "打开派蒙菜单"
        case .openMail: "进入邮件"
        case .openPass: "进入纪行"
        case .openBag: "进入背包"
        case .rewardButton: "领取页面奖励"
        case .closePage: "关闭剧情弹窗"
        case .selectMaterial: "选择交付物品"
        case .placeMaterial: "放入指定物品"
        case .submitMaterial: "交付指定物品"
        case .duration: "选择派遣时长"
        case .expeditionSlot: "进入角色选择"
        case .member: "选择派遣角色"
        case .sendExpedition: "按配置派遣"
        case .foodTab: "进入食物分类"
        case .selectFood: "选择指定食物"
        case .useFood: "使用指定食物"
        case .recovery: "使用便携营养袋"
        case .cook: "结束手动烹饪"
        case .hangoutSkip: "跳过邀约片段"
        case .openPotBag: "打开尘歌壶所在背包"
        case .gadgetsTab: "进入小道具分类"
        case .selectPot: "选择尘歌壶"
        case .placePot: "放置尘歌壶"
        case .potTravel: "进出尘歌壶"
        case .liftRod: "上钩提竿"
        case .claimGift: "领取礼物"
        }
    }
}

public struct Suggestion: Equatable, Sendable {
    public let kind: ActionKind
    public let label: String
    public let point: CGPoint
    public let rect: CGRect

    let identity: String
    public let dragEnd: CGPoint?
    public init(_ kind: ActionKind, label: String, point: CGPoint, rect: CGRect, identity: String? = nil,
                dragEnd: CGPoint? = nil) {
        self.dragEnd = dragEnd
        self.identity = identity ?? label
        self.kind = kind
        self.label = label
        self.point = point
        self.rect = rect
    }
}

public struct Analysis: Sendable {
    public let observation: Observation
    public let action: Suggestion?
    public let reason: String
}

public enum Detector {
    // The current macOS Vision model can fail with E5RT 13 on the second Chinese read.
    // Revision 2 supports simplified Chinese. Keep the normal device model unless a real
    // request failed, and never retry a failed live frame.
    private final class VisionSchedule: @unchecked Sendable {
        private let lock = NSLock()
        private var fallback = false
        var useCompatibleModel: Bool {
            #if os(macOS)
            if #available(macOS 27, *) { return true }
            #endif
            return lock.withLock { fallback }
        }
        func failed() { lock.withLock { fallback = true } }
    }
    private static let visionSchedule = VisionSchedule()
    private static let fallbackRevision = VNRecognizeTextRequest.supportedRevisions
        .filter { $0 < VNRecognizeTextRequest.defaultRevision && $0 >= 2 }.max()

    private static func runTextRequest(_ request: VNRecognizeTextRequest, image: CGImage) throws {
        do {
            try TextRecognitionFailure.perform { try VNImageRequestHandler(cgImage:image).perform([request]) }
        } catch {
            if request.recognitionLevel == .accurate { visionSchedule.failed() }
            throw error
        }
    }

    public static func decode(_ data: Data, maxPixels: Int = 3200) throws -> CGImage {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { throw TouchError.invalidImage }
        return try thumbnail(source, maxPixels: maxPixels)
    }

    private static func thumbnail(_ source: CGImageSource, maxPixels: Int) throws -> CGImage {
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixels
              ] as CFDictionary) else { throw TouchError.invalidImage }
        return image
    }

    static func clean(_ value: String) -> String {
        value.precomposedStringWithCompatibilityMapping.filter { !$0.isWhitespace }
    }

    /// Vision 归一化坐标以左下角为原点。这里一次性转成横屏截图内的左上角比例。
    static func read(_ image: CGImage, in area: CGRect, vocabulary: [String] = [],
                     inverted: Bool = false, verifyButton: Bool = false) throws -> [Label] {
        let size = CGSize(width: image.width, height: image.height)
        let box = area.scaled(to: size).integral
        guard let section = image.cropping(to: box) else { throw TouchError.invalidImage }
        let scale = max(1, min(3, 1200 / CGFloat(image.height)))
        let input: CGImage
        if inverted {
            let w = Int(box.width * 1.5), h = Int(box.height * 1.5)
            guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
                  let bytes = ctx.data?.bindMemory(to: UInt8.self, capacity: w * h) else {
                throw TouchError.invalidImage
            }
            ctx.interpolationQuality = .high
            ctx.draw(section, in: CGRect(x: 0, y: 0, width: w, height: h))
            for i in 0..<(w * h) { bytes[i] = 255 - bytes[i] }
            guard let enhanced = ctx.makeImage() else { throw TouchError.invalidImage }
            input = enhanced
        } else if scale > 1.1 {
            let w = Int(box.width * scale), h = Int(box.height * scale)
            guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
                throw TouchError.invalidImage
            }
            ctx.interpolationQuality = .high
            ctx.draw(section, in: CGRect(x: 0, y: 0, width: w, height: h))
            guard let enlarged = ctx.makeImage() else { throw TouchError.invalidImage }
            input = enlarged
        } else {
            input = section
        }
        let request = VNRecognizeTextRequest()
        if (verifyButton || visionSchedule.useCompatibleModel), let fallbackRevision {
            request.revision = fallbackRevision
        }
        request.recognitionLanguages = ["zh-Hans", "en-US"]
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.customWords = vocabulary
        request.minimumTextHeight = 0.019
        try runTextRequest(request,image:input)
        return (request.results ?? []).compactMap { observation in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            let b = observation.boundingBox
            let rect = CGRect(x: (box.minX + b.minX * box.width) / size.width,
                              y: (box.minY + (1 - b.maxY) * box.height) / size.height,
                              width: b.width * box.width / size.width, height: b.height * box.height / size.height)
            return Label(clean(candidate.string), Double(candidate.confidence), rect)
        }.sorted { $0.rect.midY < $1.rect.midY }
    }

    /// 在耗时的模板匹配、OCR 之前取得屏幕几何。读到跨屏的帧时不做任何内容识别。
    public struct Capture {
        fileprivate let source: CGImageSource
        public let pixels: CGSize

        public init(_ data: Data) throws {
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let w = info[kCGImagePropertyPixelWidth] as? Int,
                  let h = info[kCGImagePropertyPixelHeight] as? Int,
                  w > 0, h > 0 else { throw TouchError.invalidImage }
            let orientation = info[kCGImagePropertyOrientation] as? Int ?? 1
            let rotated = (5...8).contains(orientation)
            self.source = source
            pixels = CGSize(width: rotated ? h : w, height: rotated ? w : h)
        }
    }

    /// 实时读屏只为普通对白生成小图。选项使用同一次采集的原始数据，不多等一帧。
    public static func analyzeScreen(_ data: Data, settings: Settings, layout: Layout = .standard, afterClaim: Bool = false,
                                     context: ScanContext = ScanContext()) throws
        -> (analysis: Analysis, pixels: CGSize) {
        try analyzeScreen(Capture(data), settings: settings, layout: layout, afterClaim: afterClaim, context: context)
    }

    public static func analyzeScreen(_ capture: Capture, settings: Settings, layout: Layout = .standard,
                                     afterClaim: Bool = false, context: ScanContext = ScanContext()) throws -> (analysis: Analysis, pixels: CGSize) {
        let compact = (settings.dialogueEnabled && settings.usesPreset(.dialogue, for: capture.pixels)) ||
            (settings.needsWorld && settings.usesPreset(.world, for: capture.pixels)) ||
            ((settings.basics.pageActions || settings.scansDailyPanels || settings.tools.autoHook) && settings.cloudWorldAvailable(on: capture.pixels))
        let image = try thumbnail(capture.source, maxPixels: compact ? 569 : settings.livePixelLimit)
        let size = CGSize(width: image.width, height: image.height)
        var detail: CGImage?
        var cachedLimit = 0
        let result = try analyze(image, settings: settings, layout: layout, afterClaim: afterClaim, context: context) { fullText in
            guard compact else { return image }
            let limit = fullText ? 3200 : 1600
            if let detail, cachedLimit >= limit || max(capture.pixels.width, capture.pixels.height) <= CGFloat(cachedLimit) {
                return detail
            }
            let bigger = try thumbnail(capture.source, maxPixels: limit)
            detail = bigger
            cachedLimit = limit
            return bigger
        }
        return (result, size)
    }

    public static func analyze(_ image: CGImage, settings: Settings, layout: Layout = .standard, afterClaim: Bool = false,
                               context: ScanContext = ScanContext()) throws -> Analysis {
        try analyze(image, settings: settings, layout: layout, afterClaim: afterClaim, context: context) { _ in image }
    }

    static func analyze(_ image: CGImage, settings: Settings, layout: Layout, afterClaim: Bool, context: ScanContext,
                        decodeDetail: (Bool) throws -> CGImage) throws -> Analysis {
        func detailImage() throws -> CGImage { try decodeDetail(false) }
        guard image.width > image.height else { throw TouchError.portrait }
        let gray = try GrayScreen(image)
        var observation = Observation()
        let size = CGSize(width: image.width, height: image.height)
        let inner = settings.dialogueEnabled && settings.usesPreset(.dialogue, for: size)
        let cloudUI = settings.cloudWorldAvailable(on: size)
        let pages = settings.basics.pageActions || settings.scansDailyPanels || settings.tools.hangout
        let guild = cloudUI && (inner || settings.basics.expeditions || settings.tools.dailyReward)
        if inner || guild, let offset = InnerScreen.profile.eyeOffset(gray) {
            if guild, let menu = CloudInteractions.standard.guild(gray, image: image, settings: settings, layout: layout) {
                return menu
            }
            if inner {
                return try InnerScreen.profile.analyze(gray, offset: offset, settings: settings, layout: layout) {
                    try decodeDetail(true)
                }
            }
            if !settings.dialogueEnabled { return Analysis(observation: observation, action: nil, reason: "等待派遣菜单") }
        }
        if settings.dialogueEnabled && settings.basics.intertitles,
           let black = Intertitle.standard.inspect(gray) { return black }
        let cloud = settings.usesPreset(.world, for: size)
        // The HUD is also a cheap negative signal for page-only sessions. Never use
        // this classification to authorize an interaction or replace a manual marker.
        if (pages || settings.tools.autoHook) && cloud && !settings.needsWorld && CloudWorld.standard.isWorld(gray) {
            observation.hasWorldAnchor = true
            return Analysis(observation: observation, action: nil, reason: "大世界 · 等待已开启功能对应的页面")
        }
        if settings.needsWorld {
            if cloud {
                observation.hasWorldAnchor = CloudWorld.standard.isWorld(gray)
            } else if let anchor = settings.manualAnchor(.world, for: size), gray.supports(anchor) {
                observation.hasWorldAnchor = try gray.match(anchor, layout: layout)
            }
            // A manual anchor is the user's required HUD check. The cloud row
            // templates are useful only when the rest of that layout also matches.
            // Neither a hand-marked screen nor an override gets first-frame taps.
            if observation.hasWorldAnchor && (cloud || (settings.useCloudWorld && cloudUI &&
                CloudWorld.standard.isWorld(gray))) {
                let items = try CloudWorld.standard.scan(gray, image: image, settings: settings, layout: layout,
                    observation: &observation, detail: detailImage)
                observation.items = items
                if !context.potUsed, let travel = SereniteaPot.travel(observation, settings: settings, layout: layout) {
                    return travel
                }
                if cloud, settings.canPickAll, !context.triedPickupAll {
                    observation.pickupStack = PickupStack.detect(observation, gray: gray)
                }
                let world = worldAction(observation,settings:settings,layout:layout)
                if world.action != nil { return world }
                if cloud && settings.needsWorldTools {
                    if settings.tools.lowHealth, context.recoveryReady,
                       let heal = try DailyUI.recover(observation, image:image, gray:gray,
                            marks:settings.tools.learned,detail:{ try decodeDetail(true) }) { return heal }
                    if let nav = try DailyUI.standard.worldAction(observation,gray:gray,settings:settings,
                                                                  context:context,detail:{ try decodeDetail(true) }) { return nav }
                    if settings.tools.cooldowns && context.readSkills {
                        observation.cooldowns = try SkillReading.read(detailImage())
                    }
                }
                return Analysis(observation:observation,action:nil,reason:world.reason)
            }
        }
        if settings.dialogueEnabled && !observation.hasWorldAnchor {
            if let anchor = settings.manualAnchor(.dialogue, for: size), gray.supports(anchor) {
                observation.hasDialogueAnchor = try gray.match(anchor, layout: layout)
            } else if !inner {
                observation.header = try read(image, in: layout.rect(layout.dialogueHeader), vocabulary: layout.playbackTerms)
            }

            if isDialogue(observation, layout) {
                let detail = try decodeDetail(true)
                observation.options = try read(detail, in: layout.rect(layout.optionList))
                if observation.options.isEmpty {
                    observation.dialogue = try read(detail, in: layout.rect(layout.dialogueText))
                }
                if let marker = settings.manualAnchor(.choice, for: size), gray.supports(marker) {
                    observation.markedOptions = try observation.options.filter { label in
                        guard label.rect.minX > marker.center.x,
                              label.rect.minX - marker.center.x < 0.09 else { return false }
                        return try gray.match(marker, layout: layout, near: label.rect.midY)
                    }
                }
                if settings.basics.preferHighlighted {
                    observation.highlightedOptions = observation.markedOptions.filter {
                        CloudInteractions.highlighted(detail, rect: $0.rect)
                    }
                }
            }
        }
        if settings.tools.autoHook && !isDialogue(observation, layout) && !observation.hasWorldAnchor,
           let fishing = try Fishing.scan(gray, settings:settings, layout:layout, detail:detailImage) { return fishing }
        if !isDialogue(observation, layout) && !observation.hasWorldAnchor && pages {
            if cloudUI && CloudMap.standard.isMap(gray) {
                if settings.basics.teleport {
                    let map = try CloudMap.standard.scan(gray, settings: settings, layout: layout, detailImage: detailImage)
                    return PageActions.decide(map, settings: settings, layout: layout)
                }
                if CloudMap.standard.hasTravelControls(gray) {
                    return Analysis(observation: observation, action: nil, reason: "地图 · 快速传送已关闭")
                }
            }
            if settings.scansDailyPanels, let extra = try DailyPanels.scan(gray:gray,image:image,settings:settings,
                    context:context,layout:layout,afterClaim:afterClaim,detail:detailImage) { return extra }
            if settings.dialogueEnabled && settings.tools.hangout,
               let special = try Hangout.options(gray,image:{ try decodeDetail(true) },ordinaryBubbles:nil,
                    settings:settings,layout:layout) { return special }
            if let page = try PageActions.scan(gray, settings: settings, layout: layout, afterClaim: afterClaim, detailImage: detailImage) {
                return PageActions.decide(page, settings: settings, layout: layout)
            }
        }
        if !cloud && settings.needsWorld && !isDialogue(observation, layout)
            && (settings.anchors[.world] == nil || observation.hasWorldAnchor) {
            var vocabulary = settings.pickupEnabled ? settings.allowedItems : []
            if settings.basics.chests { vocabulary += layout.chestNames }
            if settings.basics.investigate { vocabulary.append("调查") }
            if settings.tools.extraInteractions { vocabulary += settings.tools.interactions }
            let detail = try detailImage()
            let area = layout.rect(layout.pickup)
            observation.items = try read(detail, in: area, vocabulary: vocabulary)
            if observation.hasWorldAnchor {
                observation.items = try WorldText.refine(observation.items, in: detail, settings: settings, layout: layout)
            }
            if settings.basics.worldActions,
               observation.items.contains(where: { $0.confidence < layout.minConfidence }) {
                // 反相灰度更利于细笔画。只重读原位置的低置信候选，结果仍须完整命中名称。
                let interactions = layout.chestNames + ["调查"]
                let alternate = try read(detail, in: area, vocabulary: interactions, inverted: true)
                observation.items = refinedWorldLabels(observation.items, alternate: alternate, layout: layout)
            }
        }
        return decide(observation, settings: settings, layout: layout)
    }

    static func isDialogue(_ obs: Observation, _ layout: Layout) -> Bool {
        obs.hasDialogueAnchor || obs.header.contains {
            $0.confidence >= layout.minConfidence && layout.playbackTerms.contains($0.text)
        }
    }

    public static func decide(_ obs: Observation, settings: Settings, layout: Layout = .standard) -> Analysis {
        func result(_ action: Suggestion?, _ reason: String) -> Analysis {
            Analysis(observation: obs, action: action, reason: reason)
        }
        if obs.guildMenu { return CloudInteractions.decideGuild(obs, settings: settings, layout: layout) }
        if obs.page != nil { return PageActions.decide(obs, settings: settings, layout: layout) }
        if settings.dialogueEnabled && isDialogue(obs, layout) {
            guard !obs.hasWorldAnchor else { return result(nil, "画面标记冲突") }
            if !obs.options.isEmpty { return choose(obs, settings: settings, layout: layout) }
            guard settings.basics.advanceDialogue else { return result(nil, "普通对白由你推进") }
            guard let caption = obs.dialogue.first(where: {
                $0.confidence >= layout.minConfidence && $0.text.count >= 2 && layout.rect(layout.dialogueText).contains($0.rect.middle)
            }) else { return result(nil, "等待剧情字幕") }
            return result(Suggestion(.advance, label: caption.text, point: layout.advancePoint, rect: caption.rect),
                          "已确认剧情控件和字幕")
        }
        if settings.needsWorld { return worldAction(obs, settings: settings, layout: layout) }
        if settings.basics.pageActions || settings.scansDailyPanels { return result(nil, "等待已开启功能对应的页面") }
        return result(nil, "等待剧情画面")
    }
}
