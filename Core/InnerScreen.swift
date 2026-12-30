import CoreGraphics
import Foundation

/// 2853×2007 触屏布局的紧凑特征。两个播放状态的按钮横坐标不同。
struct InnerScreen: Decodable {
    let pixels: [Int]
    let headerVariants: [[Int]]
    let headerY, bubbleX: Int
    let tip: [Int]
    let textRegion, optionRegion, advancePoint: [Double]
    let minHeaderScore, minBubbleScore, minTipScore: Float
    let list, eye, bubble, diamond: [UInt8]

    static let profile: InnerScreen = {
        let url = Bundle.module.url(forResource: "InnerScreen", withExtension: "json")!
        return try! JSONDecoder().decode(InnerScreen.self, from: Data(contentsOf: url))
    }()

    func matchesHeader(_ gray: GrayScreen) -> Bool {
        guard abs(gray.width - 569) <= 2 else { return false }
        return headerVariants.contains { pair in
            gray.score(list, x: pair[0], y: headerY) >= minHeaderScore &&
            gray.score(eye, x: pair[1], y: headerY) >= minHeaderScore
        }
    }

    func analyze(_ image: CGImage, _ gray: GrayScreen, settings: Settings, layout: Layout) throws -> Analysis {
        var obs = Observation()
        obs.hasDialogueAnchor = true
        let text = layout.rect(textRegion)
        guard let signature = gray.captionSignature(in: text) else {
            return Analysis(observation: obs, action: nil, reason: "剧情过渡，等待字幕")
        }
        // 播放控件、字幕笔画、底部菱形需要同时存在。没有菱形时先检查选项。
        let hasDiamond = gray.score(diamond, x: tip[0], y: tip[1]) >= minTipScore
        if hasDiamond {
            let point = CGPoint(x: advancePoint[0], y: advancePoint[1])
            let action = Suggestion(.advance, label: "普通对白", point: point, rect: text, identity: signature)
            return Analysis(observation: obs, action: action, reason: "内屏布局 · 剧情控件、字幕和继续标记均匹配")
        }
        obs.dialogue = [Label("普通对白", 1, text)]
        let area = layout.rect(optionRegion)
        let rows = gray.bubbleRows(bubble, column: bubbleX, area: area, threshold: minBubbleScore)
        guard !rows.isEmpty else {
            return Analysis(observation: obs, action: nil, reason: "未见继续标记，暂停推进")
        }
        if !settings.choiceEnabled {
            return Analysis(observation: obs, action: nil, reason: "有剧情选项，等待手动选择")
        }
        // 先定位小气泡，再仅识别同一行，避免大块背景和人物干扰 OCR。
        for center in rows {
            let left = CGFloat(bubbleX + 9) / CGFloat(gray.width)
            let row = CGRect(x: left, y: center - 0.027, width: area.maxX - left, height: 0.054)
            let labels = try Detector.read(image, in: row)
            guard labels.count == 1, let label = labels.first, label.rect.minX < 0.74,
                  abs(label.rect.midY - center) < 0.019 else {
                return Analysis(observation: obs, action: nil, reason: "选项文字未确认，等待手动选择")
            }
            obs.options.append(label)
            obs.markedOptions.append(label)
        }
        return Detector.decide(obs, settings: settings, layout: layout)
    }
}

public extension Layout {
    static func supportsInnerScreen(_ size: CGSize) -> Bool {
        guard min(size.width, size.height) > 0 else { return false }
        let pixels = InnerScreen.profile.pixels
        return abs(max(size.width, size.height) / min(size.width, size.height) - Double(pixels[0]) / Double(pixels[1])) < 0.004
    }
}

extension Detector {
    @_spi(Replay) public static func measurements(_ image: CGImage) throws -> [String: Float] {
        let gray = try GrayScreen(image)
        let p = InnerScreen.profile
        var info: [String: Float] = ["width": Float(gray.width)]
        for pair in p.headerVariants {
            info["list_\(pair[0])"] = gray.score(p.list, x: pair[0], y: p.headerY)
            info["eye_\(pair[1])"] = gray.score(p.eye, x: pair[1], y: p.headerY)
        }
        info["diamond"] = gray.score(p.diamond, x: p.tip[0], y: p.tip[1], tolerance: 2)
        info["bubble"] = gray.score(p.bubble, x: p.bubbleX, y: 295, tolerance: 3)
        info["caption"] = gray.captionSignature(in: Layout.standard.rect(p.textRegion)) == nil ? 0 : 1
        return info
    }

    @_spi(Replay) public static func measure(_ source: CGImage, x: Int, y: Int, radius: Int) throws -> [UInt8] {
        let gray = try GrayScreen(source)
        guard gray.width == 569, radius < x, radius < y, x + radius < gray.width, y + radius < gray.height else {
            throw TouchError.invalidGeometry
        }
        return ((y - radius)..<(y + radius)).flatMap { line -> [UInt8] in
            let left = line * gray.width + x - radius
            return Array(gray.data[left..<(left + 2 * radius)])
        }
    }
}
