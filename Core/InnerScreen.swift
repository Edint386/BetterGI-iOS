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
        let rows = gray.iconRows(bubble, column: column + offset, area: area, threshold: minBubbleScore)
        if settings.tools.hangout, let special = try Hangout.options(
            gray, image: optionImage, ordinaryBubbles: rows, settings: settings, layout: layout
        ) { return special }
        if rows.isEmpty {
            guard settings.basics.advanceDialogue else {
                return Analysis(observation: obs, action: nil, reason: "普通对白由你推进")
            }
            guard let signature = gray.captionSignature(in: text) else {
                return Analysis(observation: obs, action: nil, reason: "剧情过渡，等待首字")
            }
            let point = CGPoint(x: advancePoint[0], y: advancePoint[1])
            let action = Suggestion(.advance, label: "普通对白", point: point, rect: text, identity: signature)
            return Analysis(observation: obs, action: action, reason: "Duo 剧情 · 已识别眼睛图标，未见分支")
        }
        guard settings.choiceEnabled || settings.tools.hangout else {
            return Analysis(observation: obs, action: nil, reason: "有剧情选项，等待手动选择")
        }
        // 只在确实存在分支时解码高清图并做 OCR。普通对白不调用 Vision。
        let image = try optionImage()
        for center in rows {
            let left = center.x + 9 / CGFloat(gray.width)
            // 先完整读取文字行。仅在缺字或低置信度时，使用同一张高清截图再读一次。
            let row = CGRect(x: left, y: center.y - 0.022, width: area.maxX - left, height: 0.044)
            let primary = try Detector.read(image, in: row)
            let secondary: [Label]
            if Self.splitBracket(primary) != nil {
                secondary = try Detector.read(image, in: row.insetBy(dx: 0, dy: -0.002))
            } else if primary.isEmpty {
                secondary = try Detector.read(image, in: row.insetBy(dx: 0, dy: -0.005))
            } else if primary.count == 1, let label = primary.first, label.confidence < layout.minConfidence {
                let retry = Self.retryRegion(row, label: label, size: CGSize(width: image.width, height: image.height))
                secondary = try Detector.read(image, in: retry)
            } else {
                secondary = []
            }
            guard let label = Self.optionLabel(primary, secondary, center: center, settings: settings, layout: layout) else {
                return Analysis(observation: obs, action: nil, reason: "选项文字未确认，等待手动选择")
            }
            obs.options.append(label)
            obs.markedOptions.append(label)
            if settings.basics.preferHighlighted, CloudInteractions.highlighted(image, rect: label.rect) {
                obs.highlightedOptions.append(label)
            }
        }
        return Detector.decide(obs, settings: settings, layout: layout)
    }

    /// 括号里的动作提示容易把末尾的描边也读成字。复核时只略过右括号，
    /// 仍须和完整行的正文逐字相符。其余文字保持全宽，减少上下留白。
    static func retryRegion(_ row: CGRect, label: Label, size: CGSize) -> CGRect {
        let text = Detector.clean(label.text)
        if text.hasPrefix("("), text.hasSuffix(")"), !Detector.optionKey(text).isEmpty {
            let halfGlyph = 0.5 * label.rect.height * size.height / size.width
            let end = label.rect.maxX - halfGlyph
            if end > label.rect.midX && end > row.minX && end < row.maxX {
                return CGRect(x: row.minX, y: row.minY, width: end - row.minX, height: row.height)
            }
        }
        return row.insetBy(dx: 0, dy: 0.001)
    }

    /// A compressed right parenthesis can form a separate Vision observation.
    /// Only re-read this case when it touches the matching row and there are no other fragments.
    static func splitBracket(_ labels: [Label]) -> Label? {
        guard labels.count == 2 else { return nil }
        let pair = labels.sorted { $0.rect.minX < $1.rect.minX }
        let body = pair[0], suffix = pair[1]
        let t = Detector.clean(body.text)
        guard t.first == "(", !t.contains(")"), !Detector.optionKey(t).isEmpty,
              Detector.clean(suffix.text) == ")", suffix.rect.width < 0.020,
              (-0.003...0.010).contains(suffix.rect.minX - body.rect.maxX),
              abs(suffix.rect.midY - body.rect.midY) < 0.007 else { return nil }
        return Label(t + ")", min(body.confidence,suffix.confidence), body.rect.union(suffix.rect))
    }

    static func optionLabel(_ primary: [Label], _ secondary: [Label], center: CGPoint,
                            settings: Settings, layout: Layout) -> Label? {
        guard secondary.count <= 1 else { return nil }
        let rows: [Label]
        if primary.count > 1 {
            guard let joined = splitBracket(primary), let other = secondary.first,
                  other.confidence >= layout.minConfidence, Detector.clean(other.text) == joined.text else { return nil }
            rows = [joined,other]
        } else {
            rows = primary + secondary
        }
        guard let best = rows.max(by: { $0.confidence < $1.confidence }),
              best.confidence >= layout.minConfidence else { return nil }
        let key = Detector.optionKey(best.text)
        guard !key.isEmpty, rows.allSatisfy({ label in
            let r = label.rect
            return r.minX > center.x && r.minX < 0.74 && abs(r.midY - center.y) < 0.019 &&
                best.rect.contains(r.middle) && r.contains(best.rect.middle) &&
                Detector.optionKey(label.text) == key
        }) else { return nil }
        // 复读不能移除用户指定的暂停词或敏感提示；原文还会在 choose 中统一检查。
        if rows.count > 1 && rows.contains(where: {
            Detector.containsAny($0.text, settings.basics.pauseWords + layout.sensitiveTerms)
        }) { return nil }
        return best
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
