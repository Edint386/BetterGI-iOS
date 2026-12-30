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
    public var markedOptions: [Label] = []

    public init() {}
}

public enum ActionKind: String, Codable, Sendable {
    case pickup, advance, choose

    public var title: String {
        switch self {
        case .pickup: "拾取"
        case .advance: "推进剧情"
        case .choose: "选择对白"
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
    static func read(_ image: CGImage, in area: CGRect, vocabulary: [String] = []) throws -> [Label] {
        let size = CGSize(width: image.width, height: image.height)
        let box = area.scaled(to: size).integral
        guard let section = image.cropping(to: box) else { throw TouchError.invalidImage }
        let scale = max(1, min(3, 1200 / CGFloat(image.height)))
        let input: CGImage
        if scale > 1.1 {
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

    /// 实时读屏只为普通对白生成小图。选项使用同一次采集的原始数据，不多等一帧。
    public static func analyzeScreen(_ data: Data, settings: Settings, layout: Layout = .standard) throws
        -> (analysis: Analysis, pixels: CGSize) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { throw TouchError.invalidImage }
        let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let extent = CGSize(width: info?[kCGImagePropertyPixelWidth] as? Int ?? 0,
                            height: info?[kCGImagePropertyPixelHeight] as? Int ?? 0)
        let compact = settings.innerScreenPreset && settings.dialogueEnabled && Layout.supportsDuoDialogue(extent)
        let image = try thumbnail(source, maxPixels: compact ? 1138 : settings.livePixelLimit)
        let size = CGSize(width: image.width, height: image.height)
        let result = try analyze(image, settings: settings, layout: layout) {
            guard compact else { return image }
            return try thumbnail(source, maxPixels: settings.livePixelLimit)
        }
        return (result, size)
    }

    public static func analyze(_ image: CGImage, settings: Settings, layout: Layout = .standard) throws -> Analysis {
        try analyze(image, settings: settings, layout: layout) { image }
    }

    private static func analyze(_ image: CGImage, settings: Settings, layout: Layout,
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
        if let anchor = settings.anchors[.world], settings.pickupEnabled {
            observation.hasWorldAnchor = try gray.match(anchor, layout: layout)
        }
        if settings.dialogueEnabled && !observation.hasWorldAnchor {
            if let anchor = settings.anchors[.dialogue] {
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
                if let marker = settings.anchors[.choice] {
                    observation.markedOptions = try observation.options.filter { label in
                        guard label.rect.minX > marker.center.x,
                              label.rect.minX - marker.center.x < 0.09 else { return false }
                        return try gray.match(marker, layout: layout, near: label.rect.midY)
                    }
                }
            }
        }
        if settings.pickupEnabled && !isDialogue(observation, layout)
            && (settings.anchors[.world] == nil || observation.hasWorldAnchor) {
            observation.items = try read(detailImage(), in: layout.rect(layout.pickup), vocabulary: settings.allowedItems)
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
        func sensitive(_ text: String) -> Bool { layout.sensitiveTerms.contains { text.contains($0) } }
        if settings.dialogueEnabled && isDialogue(obs, layout) {
            guard !obs.hasWorldAnchor else { return result(nil, "画面标记冲突") }
            if !obs.options.isEmpty {
                guard settings.choiceEnabled else { return result(nil, "有剧情选项，等待手动选择") }
                guard !obs.options.contains(where: { sensitive($0.text) }) else {
                    return result(nil, "选项涉及确认或消耗，等待手动处理")
                }
                guard obs.options.allSatisfy({ $0.confidence >= layout.minConfidence }) else {
                    return result(nil, "选项文字置信度不足，等待手动选择")
                }
                guard let option = obs.markedOptions.last,
                      obs.options.allSatisfy({ obs.markedOptions.contains($0) }),
                      layout.rect(layout.optionList).contains(option.rect.middle) else {
                    return result(nil, "选项气泡未全部确认")
                }
                return result(Suggestion(.choose, label: option.text, point: option.rect.middle, rect: option.rect),
                              "普通对白，选择最下方一项")
            }
            guard let caption = obs.dialogue.first(where: {
                $0.confidence >= layout.minConfidence && $0.text.count >= 2 && layout.rect(layout.dialogueText).contains($0.rect.middle)
            }) else { return result(nil, "等待剧情字幕") }
            return result(Suggestion(.advance, label: caption.text, point: layout.advancePoint, rect: caption.rect),
                          "已确认剧情控件和字幕")
        }
        if settings.pickupEnabled {
            if settings.anchors[.world] != nil && !obs.hasWorldAnchor { return result(nil, "等待大世界标记") }
            let allowed = Set(settings.allowedItems.map(clean))
            let hits = obs.items.filter {
                let text = clean($0.text)
                return allowed.contains(text) && !text.isEmpty && !sensitive(text) &&
                    $0.confidence >= layout.minConfidence && layout.rect(layout.pickup).contains($0.rect.middle) &&
                    (0.014...0.078).contains($0.rect.height)
            }
            if let item = hits.first {
                return result(Suggestion(.pickup, label: item.text, point: item.rect.middle, rect: item.rect), "物品名称与白名单完全匹配")
            }
            return result(nil, obs.items.isEmpty ? "未找到拾取条或剧情" : "没有匹配的白名单物品")
        }
        return result(nil, "等待剧情画面")
    }
}
