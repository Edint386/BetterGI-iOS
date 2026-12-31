import Foundation
import CoreGraphics

/// Duo 云游戏界面的局部灰度特征。纵坐标随选项数和物品数变化，必须从实帧重新定位。
struct CloudInteractions: Decodable {
    let marker, label, name, daily: [UInt8]
    let goblet, gobletText, ore, oreText, statueIce: [UInt8]

    static let standard: CloudInteractions = {
        let url = Bundle.module.url(forResource: "CloudInteractions", withExtension: "json")!
        return try! JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }()

    /// 只在已匹配剧情眼睛的画面调用。NPC 的姓名、地图图标、完整黄字和右侧间隙相互独立。
    func guild(_ gray: GrayScreen, image: CGImage, settings: Settings, layout: Layout) -> Analysis? {
        let width = CGFloat(gray.width)
        let x = Int((width * 0.643).rounded())
        let center = gray.width / 2
        let knownNPC = gray.bestMatch(name, x: center, y: 322, tolerance: 4, columns: 38).score >= 0.74
        // 姓名正淡入、但已显出协会菜单时，不让末尾两行聊天气泡接管选择。
        let commissions = gray.columnHits(daily, columns: 17, column: x, range: 96...286, threshold: 0.80)
        if !knownNPC && commissions.isEmpty {
            return nil
        }
        let icons = gray.columnHits(marker, columns: 16, column: x, range: 98...308, threshold: 0.78)
        var obs = Observation()
        obs.hasDialogueAnchor = true
        if icons.isEmpty && commissions.isEmpty {
            return nil
        }
        // 协会菜单内还混有聊天气泡，不能把“关于…”当成自动选末项的普通剧情。
        obs.guildMenu = true
        if knownNPC, commissions.count == 1, let icon = commissions.first {
            let text = gray.bestMatch(DailyUI.standard.commission, x: icon.x + 60, y: icon.y, tolerance: 2, columns: 100)
            let rect = gray.normalized(x: text.x, y: text.y, columns: 100, lines: 12)
            if text.score >= 0.76, abs(text.y - icon.y) <= 2, gray.trailingGap(x: text.x + 51, y: text.y),
               Self.hasGoldText(image, rect: rect) {
                obs.commissionEntry = Label("领取「每日委托」奖励", Double(min(icon.score, text.score)), rect)
            }
        }
        if knownNPC, icons.count == 1, let icon = icons.first {
            let word = gray.bestMatch(label, x: icon.x + 32, y: icon.y, tolerance: 2, columns: 44)
            let rect = gray.normalized(x: word.x, y: word.y, columns: 44, lines: 12)
            if word.score >= 0.76, abs(word.y - icon.y) <= 2,
               gray.trailingGap(x: word.x + 23, y: word.y),
               Self.hasGoldText(image, rect: rect) {
                obs.guildEntry = Label("探索派遣", Double(min(word.score, icon.score)), rect)
            }
        }
        return Self.decideGuild(obs, settings: settings, layout: layout)
    }

    static func highlighted(_ image: CGImage, rect: CGRect) -> Bool {
        hasGoldText(image, rect: rect, requireContrast: true)
    }

    private static func hasGoldText(_ image: CGImage, rect: CGRect, requireContrast: Bool = false) -> Bool {
        let area = rect.scaled(to: CGSize(width: image.width, height: image.height)).integral
        guard let sample = image.cropping(to: area),
              let context = CGContext(data: nil, width: 44, height: 12, bitsPerComponent: 8, bytesPerRow: 44 * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.noneSkipLast.rawValue),
              let bytes = context.data?.assumingMemoryBound(to: UInt8.self) else { return false }
        context.draw(sample, in: CGRect(x: 0, y: 0, width: 44, height: 12))
        var strokes = 0
        var background = 0
        var white = 0
        for i in stride(from: 0, to: 44 * 12 * 4, by: 4) {
            let r = Int(bytes[i]), g = Int(bytes[i + 1]), b = Int(bytes[i + 2])
            if r > 155 && g > 126 && r > b + 60 && g > b + 32 { strokes += 1 }
            if max(r, g, b) < 140 { background += 1 }
            if min(r, g, b) > 175 { white += 1 }
        }
        if requireContrast && (background < 65 || white > strokes / 2) { return false }
        return strokes >= 40
    }

    static func decideGuild(_ obs: Observation, settings: Settings, layout: Layout,
                            dailyFinished: Bool = false) -> Analysis {
        func hold(_ why: String) -> Analysis { Analysis(observation: obs, action: nil, reason: why) }
        if settings.tools.dailyReward, !dailyFinished, let entry = obs.commissionEntry {
            guard obs.guildMenu, obs.hasDialogueAnchor, !obs.hasWorldAnchor, !obs.hasIntertitle,
                  obs.page == nil, obs.options.isEmpty, obs.controls.isEmpty,
                  entry.text == "领取「每日委托」奖励", entry.confidence >= 0.76,
                  layout.rect(layout.optionList).contains(entry.rect.middle),
                  !Detector.containsAny("凯瑟琳" + entry.text, settings.basics.pauseWords)
            else { return hold("每日委托未确认或命中暂停词") }
            return Analysis(observation: obs, action: Suggestion(.daily, label: entry.text, point: entry.rect.middle,
                            rect: entry.rect), reason: "凯瑟琳菜单 · 委托图标与黄色领奖文字已确认")
        }
        guard settings.basics.expeditions, settings.basics.enterExpeditions else {
            return hold("凯瑟琳菜单 · 等待手动选择")
        }
        guard obs.guildMenu, obs.hasDialogueAnchor, !obs.hasWorldAnchor, !obs.hasIntertitle,
              obs.page == nil, obs.options.isEmpty, obs.controls.isEmpty,
              let entry = obs.guildEntry, entry.text == "探索派遣", entry.confidence >= 0.76,
              layout.rect(layout.optionList).contains(entry.rect.middle),
              !Detector.containsAny("凯瑟琳 探索派遣", settings.basics.pauseWords) else {
            return hold("凯瑟琳菜单 · 未确认可领取的探索派遣")
        }
        let action = Suggestion(.openExpedition, label: entry.text, point: entry.rect.middle, rect: entry.rect)
        return Analysis(observation: obs, action: action, reason: "凯瑟琳菜单 · 已核对派遣图标与黄字")
    }

    /// 左侧物品图、完整名称和结尾空白同时一致时省去 OCR。名称仍须经过白名单和排除规则。
    func drops(_ gray: GrayScreen, column: Int, area: CGRect) -> [Label] {
        var result = [Label]()
        let ys = Int(area.minY * CGFloat(gray.height))...Int(area.maxY * CGFloat(gray.height))
        for (icon, text, item) in [(goblet, gobletText, "流放者之杯"), (ore, oreText, "精锻用良矿")] {
            for hit in gray.columnHits(icon, columns: 15, column: column, range: ys, threshold: 0.78) {
                let word = gray.bestMatch(text, x: hit.x + 39, y: hit.y, tolerance: 2, columns: 54)
                guard word.score >= 0.77, abs(word.y - hit.y) <= 2,
                      gray.trailingGap(x: word.x + 28, y: word.y) else { continue }
                let rect = gray.normalized(x: word.x, y: word.y, columns: 54, lines: 12)
                result.append(Label(item, Double(min(hit.score, word.score)), rect))
            }
        }
        return result
    }
}

extension GrayScreen {
    func normalized(x: Int, y: Int, columns: Int, lines: Int) -> CGRect {
        CGRect(x: CGFloat(x - columns / 2) / CGFloat(width), y: CGFloat(y - lines / 2) / CGFloat(height),
               width: CGFloat(columns) / CGFloat(width), height: CGFloat(lines) / CGFloat(height))
    }

    func trailingGap(x: Int, y: Int) -> Bool {
        guard x > 0, x + 10 <= width, y >= 5, y + 5 < height else { return false }
        var bright = 0
        for row in (y - 5)..<(y + 5) {
            let first = row * width + x
            for i in first..<(first + 10) where data[i] > 159 {
                bright += 1
                if bright >= 8 { return false }
            }
        }
        return true
    }

    /// 一次扫描可处理多行。先排除没有图标亮笔画的位置，再在三像素范围内精确定位。
    func columnHits(_ pattern: [UInt8], columns: Int, column: Int, range: ClosedRange<Int>,
                    threshold: Float) -> [(x: Int, y: Int, score: Float)] {
        guard column > 5 && column + 5 < width else { return [] }
        var matches: [(x: Int, y: Int, score: Float)] = []
        for y in stride(from: range.lowerBound, through: range.upperBound, by: 5) {
            if let previous = matches.last, y - previous.y < 13 { continue }
            let start = y * width + column
            guard y >= 4, y + 4 < height,
                  data[start] > 120 || data[start - 3] > 120 || data[start + 3] > 120 ||
                  data[start - 3 * width] > 120 || data[start + 3 * width] > 120 else { continue }
            let found = bestMatch(pattern, x: column, y: y, tolerance: 3, columns: columns)
            if found.score >= threshold { matches.append((found.x, found.y, found.score)) }
        }
        return matches
    }
}
