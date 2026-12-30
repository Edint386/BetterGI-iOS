import CoreGraphics
import Foundation
import ImageIO
import Vision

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
    public var page: GamePage?
    public var pageLabels: [Label] = []
    public var controls: [Label] = []

    public init() {}
}

public enum ActionKind: String, Codable, Sendable {
    case pickup, advance, intertitle, choose, chest, investigate
    case teleport, mail, battlePass, expedition, redispatch, dismissReward

    var isPageAction: Bool {
        switch self {
        case .pickup, .advance, .intertitle, .choose, .chest, .investigate: false
        default: true
        }
    }

    public var title: String {
        switch self {
        case .pickup: "拾取"
        case .advance: "推进剧情"
        case .intertitle: "黑幕继续"
        case .choose: "选择对白"
        case .chest: "开启宝箱"
        case .investigate: "调查"
        case .teleport: "快速传送"
        case .mail: "领取邮件附件"
        case .battlePass: "领取纪行奖励"
        case .expedition: "领取派遣奖励"
        case .redispatch: "再次派遣"
        case .dismissReward: "收起奖励"
        }
    }
}

public struct Suggestion: Equatable, Sendable {
    public let kind: ActionKind
    public let label: String
    public let point: CGPoint
    public let rect: CGRect

    let identity: String
    public init(_ kind: ActionKind, label: String, point: CGPoint, rect: CGRect, identity: String? = nil) {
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
                     inverted: Bool = false) throws -> [Label] {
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
        request.recognitionLanguages = ["zh-Hans", "en-US"]
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.customWords = vocabulary
        request.minimumTextHeight = 0.019
        try VNImageRequestHandler(cgImage: input, options: [:]).perform([request])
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
    public static func analyzeScreen(_ data: Data, settings: Settings, layout: Layout = .standard, afterClaim: Bool = false) throws
        -> (analysis: Analysis, pixels: CGSize) {
        try analyzeScreen(Capture(data), settings: settings, layout: layout, afterClaim: afterClaim)
    }

    public static func analyzeScreen(_ capture: Capture, settings: Settings, layout: Layout = .standard,
                                     afterClaim: Bool = false) throws -> (analysis: Analysis, pixels: CGSize) {
        let compact = settings.innerScreenPreset && settings.dialogueEnabled && Layout.supportsDuoDialogue(capture.pixels)
        let image = try thumbnail(capture.source, maxPixels: compact ? 569 : settings.livePixelLimit)
        let size = CGSize(width: image.width, height: image.height)
        let result = try analyze(image, settings: settings, layout: layout, afterClaim: afterClaim) {
            guard compact else { return image }
            return try thumbnail(capture.source, maxPixels: settings.livePixelLimit)
        }
        return (result, size)
    }

    public static func analyze(_ image: CGImage, settings: Settings, layout: Layout = .standard, afterClaim: Bool = false) throws -> Analysis {
        try analyze(image, settings: settings, layout: layout, afterClaim: afterClaim) { image }
    }

    private static func analyze(_ image: CGImage, settings: Settings, layout: Layout, afterClaim: Bool,
                                detailImage: () throws -> CGImage) throws -> Analysis {
        guard image.width > image.height else { throw TouchError.portrait }
        let gray = try GrayScreen(image)
        var observation = Observation()
        let inner = settings.dialogueEnabled && settings.innerScreenPreset &&
            Layout.supportsDuoDialogue(CGSize(width: image.width, height: image.height))
        if inner, let offset = InnerScreen.profile.eyeOffset(gray) {
            return try InnerScreen.profile.analyze(gray, offset: offset, settings: settings, layout: layout,
                                                   optionImage: detailImage)
        }
        if settings.dialogueEnabled && settings.basics.intertitles,
           let black = Intertitle.standard.inspect(gray) { return black }
        if let anchor = settings.anchors[.world], settings.needsWorld, gray.supports(anchor) {
            observation.hasWorldAnchor = try gray.match(anchor, layout: layout)
        }
        if settings.dialogueEnabled && !observation.hasWorldAnchor {
            if let anchor = settings.anchors[.dialogue], gray.supports(anchor) {
                observation.hasDialogueAnchor = try gray.match(anchor, layout: layout)
            } else if !inner {
                observation.header = try read(image, in: layout.rect(layout.dialogueHeader), vocabulary: layout.playbackTerms)
            }

            if isDialogue(observation, layout) {
                let detail = try detailImage()
                observation.options = try read(detail, in: layout.rect(layout.optionList))
                if observation.options.isEmpty {
                    observation.dialogue = try read(detail, in: layout.rect(layout.dialogueText))
                }
                if let marker = settings.anchors[.choice], gray.supports(marker) {
                    observation.markedOptions = try observation.options.filter { label in
                        guard label.rect.minX > marker.center.x,
                              label.rect.minX - marker.center.x < 0.09 else { return false }
                        return try gray.match(marker, layout: layout, near: label.rect.midY)
                    }
                }
            }
        }
        if !isDialogue(observation, layout) && !observation.hasWorldAnchor && settings.basics.pageActions {
            if let page = try PageActions.scan(gray, settings: settings, layout: layout, afterClaim: afterClaim, detailImage: detailImage) {
                return PageActions.decide(page, settings: settings, layout: layout)
            }
        }
        if settings.needsWorld && !isDialogue(observation, layout)
            && (settings.anchors[.world] == nil || observation.hasWorldAnchor) {
            var vocabulary = settings.pickupEnabled ? settings.allowedItems : []
            if settings.basics.chests { vocabulary += layout.chestNames }
            if settings.basics.investigate { vocabulary.append("调查") }
            let detail = try detailImage()
            let area = layout.rect(layout.pickup)
            observation.items = try read(detail, in: area, vocabulary: vocabulary)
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
        if obs.page != nil { return PageActions.decide(obs, settings: settings, layout: layout) }
        if settings.dialogueEnabled && isDialogue(obs, layout) {
            guard !obs.hasWorldAnchor else { return result(nil, "画面标记冲突") }
            if !obs.options.isEmpty { return choose(obs, settings: settings, layout: layout) }
            guard let caption = obs.dialogue.first(where: {
                $0.confidence >= layout.minConfidence && $0.text.count >= 2 && layout.rect(layout.dialogueText).contains($0.rect.middle)
            }) else { return result(nil, "等待剧情字幕") }
            return result(Suggestion(.advance, label: caption.text, point: layout.advancePoint, rect: caption.rect),
                          "已确认剧情控件和字幕")
        }
        if settings.needsWorld { return worldAction(obs, settings: settings, layout: layout) }
        if settings.basics.pageActions { return result(nil, "等待已开启功能对应的页面") }
        return result(nil, "等待剧情画面")
    }
}
