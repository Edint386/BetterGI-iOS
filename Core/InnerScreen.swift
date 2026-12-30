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

    /// 和桌面版相同，以隐藏界面的眼睛为主标识。播放状态变化会使眼睛横移。
    func eyeOffset(_ gray: GrayScreen) -> Int? {
        guard Layout.supportsDuoDialogue(CGSize(width: gray.width, height: gray.height)) else { return nil }
        var best: (Float, Int) = (-1, 0)
        for pair in headerVariants {
            let x = Int((Double(pair[1]) * Double(gray.width) / 569).rounded())
            let match = gray.bestMatch(eye, x: x, y: headerY, tolerance: 5)
            if match.score > best.0 { best = (match.score, match.x - x) }
        }
        return best.0 >= minHeaderScore ? best.1 : nil
    }

    func analyze(_ gray: GrayScreen, offset: Int, settings: Settings, layout: Layout,
                 optionImage: () throws -> CGImage) throws -> Analysis {
        var obs = Observation()
        obs.hasDialogueAnchor = true
        let text = layout.rect(textRegion)
        let area = layout.rect(optionRegion)
        // 选项优先。即使继续标记仍停留在动画里，也不会覆盖选项。
        let column = Int((Double(bubbleX) * Double(gray.width) / 569).rounded())
        let rows = gray.bubbleRows(bubble, column: column + offset, area: area, threshold: minBubbleScore)
        if rows.isEmpty {
            guard let signature = gray.captionSignature(in: text) else {
                return Analysis(observation: obs, action: nil, reason: "剧情过渡，等待首字")
            }
            let point = CGPoint(x: advancePoint[0], y: advancePoint[1])
            let action = Suggestion(.advance, label: "普通对白", point: point, rect: text, identity: signature)
            return Analysis(observation: obs, action: action, reason: "Duo 剧情 · 已识别眼睛图标，未见分支")
        }
        guard settings.choiceEnabled else {
            return Analysis(observation: obs, action: nil, reason: "有剧情选项，等待手动选择")
        }
        // 只在确实存在分支时解码高清图并做 OCR。普通对白不调用 Vision。
        let image = try optionImage()
        for center in rows {
            let left = center.x + 9 / CGFloat(gray.width)
            let row = CGRect(x: left, y: center.y - 0.027, width: area.maxX - left, height: 0.054)
            let labels = try Detector.read(image, in: row)
            guard labels.count == 1, let label = labels.first, label.rect.minX < 0.74,
                  abs(label.rect.midY - center.y) < 0.019 else {
                return Analysis(observation: obs, action: nil, reason: "选项文字未确认，等待手动选择")
            }
            obs.options.append(label)
            obs.markedOptions.append(label)
        }
        return Detector.decide(obs, settings: settings, layout: layout)
    }
}

public extension Layout {
    static func supportsDuoDialogue(_ size: CGSize) -> Bool {
        guard min(size.width, size.height) > 0 else { return false }
        let aspect = max(size.width, size.height) / min(size.width, size.height)
        return supportsInnerScreen(size) || abs(aspect - 2034.0 / 1398.0) < 0.006
    }

    static func supportsInnerScreen(_ size: CGSize) -> Bool {
        guard min(size.width, size.height) > 0 else { return false }
        let pixels = InnerScreen.profile.pixels
        return abs(max(size.width, size.height) / min(size.width, size.height) - Double(pixels[0]) / Double(pixels[1])) < 0.006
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
