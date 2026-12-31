import CoreGraphics
import Foundation

/// 中文云·原神的 Duo 触屏界面。在高 400 的灰度图找图标，点按始终使用相对坐标。
struct CloudWorld: Decodable {
    let menu, hud, search, box, searchText, ordinaryText: [UInt8]
    static let standard: CloudWorld = {
        let url = Bundle.module.url(forResource: "CloudWorld", withExtension: "json")!
        return try! JSONDecoder().decode(CloudWorld.self, from: Data(contentsOf: url))
    }()

    func isWorld(_ gray: GrayScreen) -> Bool {
        let w = Double(gray.width)
        return gray.score(menu, x: Int((w * 0.038).rounded()), y: 18, tolerance: 3) >= 0.80 &&
            gray.score(hud, x: Int((w * 0.18).rounded()), y: 17, tolerance: 3) >= 0.80
    }

    /// 只有对应图标、整行字形、右侧字间空隙同时满足，才直接确认。
    /// 例如“调查机关”不能被截断成“调查”。
    private func caption(_ gray: GrayScreen, icon: CGPoint, chest: Bool) -> Label? {
        let w = CGFloat(gray.width), h = CGFloat(gray.height)
        let cols = chest ? 56 : 24
        let x = Int((icon.x * w).rounded()) + (chest ? 39 : 23)
        let y = Int((icon.y * h).rounded())
        let match = gray.bestMatch(chest ? ordinaryText : searchText, x: x, y: y, tolerance: 2, columns: cols)
        guard match.score >= (chest ? 0.78 : 0.80) else { return nil }
        if chest {
            // 不同宝箱共享“的宝箱”，还要单独确认前两个字。
            let prefix = (0..<12).flatMap { ordinaryText[($0 * cols)..<($0 * cols + 24)] }
            guard gray.bestMatch(prefix, x: match.x - 16, y: match.y, tolerance: 1, columns: 24).score >= 0.73
            else { return nil }
        }
        let end = match.x + (chest ? 26 : 11)
        var bright = 0
        for line in (match.y - 5)..<(match.y + 5) {
            let start = line * gray.width + end
            bright += gray.data[start..<(start + 12)].filter { $0 > 175 }.count
        }
        guard bright < 8 else { return nil }
        let rect = CGRect(x: CGFloat(match.x - cols / 2) / w, y: CGFloat(match.y - 6) / h,
                          width: CGFloat(cols) / w, height: 12 / h)
        return Label(chest ? "普通的宝箱" : "调查", min(1, Double(match.score)), rect)
    }

    func scan(_ gray: GrayScreen, image: CGImage, settings: Settings, layout: Layout,
              observation: inout Observation,
              detail: () throws -> CGImage) throws -> [Label] {
        let area = layout.rect(layout.pickup)
        let col = Int((Double(gray.width) * 0.60).rounded())
        let lenses = gray.iconRows(search, column: col, area: area, threshold: 0.78)
        let boxes = gray.iconRows(box, column: col, area: area, threshold: 0.78)
        // The interaction may not have a readable title, or its switch may be off.
        // Either way it prevents a tap above the stack.
        observation.interactionIconVisible = !lenses.isEmpty || !boxes.isEmpty
        var rows = lenses.compactMap { caption(gray, icon: $0, chest: false) }
        rows += boxes.compactMap { caption(gray, icon: $0, chest: true) }
        var known = lenses + boxes
        if settings.pickupEnabled && hasOtherText(gray, area: area, known: known) {
            let drops = CloudInteractions.standard.drops(gray, column: col, area: area).filter { drop in
                !known.contains(where: { abs($0.y - drop.rect.midY) < 0.02 })
            }
            rows.append(contentsOf: drops)
            observation.visibleDrops.append(contentsOf: drops)
            known.append(contentsOf: drops.map(\.rect.middle))
        }
        observation.verifiedWorldRows = rows
        let optionalMode = settings.pickupEnabled && (settings.tools.lootMode != .allow || settings.tools.fuzzyLoot) &&
            settings.usesPreset(.world, for: CGSize(width:gray.width,height:gray.height))
        let colors = optionalMode ? try ScreenColor(image,width:gray.width) : nil
        if let colors, settings.tools.lootMode.usesFastRows, settings.basics.excludedItems.isEmpty {
            let rapid = colors.coloredLoot(gray, area: area, skipping: known,
                                           refineCenters: settings.tools.lootMode == .batch)
            rows += rapid
            observation.immediateLoot += rapid
            known += rapid.map(\.rect.middle)
        }

        // 仅为其余物品和其他种类的宝箱调用 Vision。截去左侧图标和数量，保留完整文字。
        let missingChest = settings.basics.chests && boxes.contains { icon in
            !rows.contains { abs($0.rect.midY - icon.y) < 0.02 }
        }
        // A verified, complete “调查” label is already handled by its own switch.
        // Only an unresolved magnifier (e.g. “调查机关”) needs the extra-interaction OCR.
        let extra = settings.tools.extraInteractions
        let missingInteraction = extra && lenses.contains { icon in
            !rows.contains { $0.text == "调查" && abs($0.rect.midY - icon.y) < 0.02 }
        }
        let pot = settings.tools.pot != .off
        guard missingChest || missingInteraction ||
                ((settings.pickupEnabled || extra || pot) && hasOtherText(gray, area: area, known: known)) else {
            return rows
        }
        let crop = CGRect(x: 0.615, y: area.minY, width: 0.193, height: area.height)
        let sharp = try detail()
        let raw = try Detector.read(sharp, in: crop, vocabulary: settings.allowedItems + layout.chestNames +
                                    (extra ? settings.tools.interactions : []) + (pot ? SereniteaPot.vocabulary : []))
        let labels = missingChest ? try WorldText.refine(raw, in: sharp, settings: settings,
                                                         layout: layout, chestRows: boxes) : raw
        for label in labels {
            let rect = label.rect
            guard rect.minX < 0.646, rect.height < 0.05,
                  !rows.contains(where: { abs($0.rect.midY - rect.midY) < 0.02 }) else { continue }
            let boxIcon = boxes.contains { abs($0.y - rect.midY) < 0.02 }
            let lens = lenses.contains { abs($0.y - rect.midY) < 0.02 }
            if pot && label.text.contains("尘歌壶") {
                let icon = CGRect(x: 0.59, y: rect.midY-0.016, width: 0.021, height: 0.032)
                if !boxIcon && !lens && labels.count == 1 && known.isEmpty &&
                    gray.hasEdges(in: icon) && gray.hasPickupButton(at: rect.midY) {
                    observation.potRow = label
                }
                observation.interactionIconVisible = true
                continue
            }
            if extra, !boxIcon, Detector.additionalInteraction(label.text, settings: settings, layout: layout) {
                let icon = CGRect(x: 0.59, y: rect.midY-0.016, width: 0.021, height: 0.032)
                if lens || (gray.hasEdges(in: icon) && gray.hasPickupButton(at: rect.midY)) { rows.append(label) }
                continue
            }
            guard !lens else { continue }
            if layout.chestNames.contains(label.text) {
                guard boxIcon else { continue }
            } else {
                let iconArea = CGRect(x: 0.59, y: rect.midY - 0.016, width: 0.021, height: 0.032)
                guard !boxIcon, label.text != "调查", gray.hasEdges(in: iconArea) else { continue }
                if let colors, colors.coloredIcon(Int(rect.midY*400)), gray.hasPickupButton(at: rect.midY) {
                    observation.visibleDrops.append(label)
                }
                // 高置信完整白名单物品还须有物品图、首字、同一按钮的上下边线。
                if label.confidence >= 0.8, settings.pickupNames.contains(label.text),
                   gray.hasPickupButton(at: rect.midY) { observation.verifiedWorldRows.append(label) }
            }
            rows.append(label)
        }
        return rows
    }

    /// 物品名的首字有亮笔画。忽略已由交互图标定位的行，避免静止调查提示反复跑 OCR。
    private func hasOtherText(_ gray: GrayScreen, area: CGRect, known: [CGPoint]) -> Bool {
        let left = Int(Double(gray.width) * 0.62)
        let height = CGFloat(gray.height)
        let grid = known.first.map { $0.y * height }
        var strokes = 0
        for y in Int(area.minY * height)..<Int(area.maxY * height) {
            if let grid {
                // 行间距约 6.8% 屏高，跳过已经确认的行及按钮之间的风景。
                let pitch = 0.068 * height
                let offset = CGFloat(y) - grid
                if abs(offset - (offset / pitch).rounded() * pitch) > 6 ||
                    known.contains(where: { abs($0.y * height - CGFloat(y)) < 10 }) { continue }
            }
            let start = y * gray.width + left
            // 首字左侧的间隙位于半透明深色按钮内，亮色环境特效容易误触发 OCR。
            if gray.data[start - 2] > 158 { continue }
            for i in start..<(start + 13) where gray.data[i] > 150 {
                if Int(gray.data[i]) - Int(min(gray.data[i - 2], gray.data[i + 2])) > 42 {
                    strokes += 1
                    if strokes >= 6 { return true }
                }
            }
        }
        return false
    }
}

extension GrayScreen {
    func hasPickupButton(at row: CGFloat) -> Bool {
        let y = Int((row * CGFloat(height)).rounded())
        let left = Int((0.595 * CGFloat(width)).rounded())
        guard y > 15 && y + 15 < height else { return false }
        func border(_ center: Int) -> Bool {
            for j in (center - 2)...(center + 2) {
                let offset = j * width + left
                var edges = 0
                for x in 0..<47 where abs(Int(data[offset + x - width]) - Int(data[offset + x + width])) >= 20 {
                    edges += 1
                }
                if edges >= 24 { return true }
            }
            return false
        }
        return border(y - 11) && border(y + 11)
    }
}
