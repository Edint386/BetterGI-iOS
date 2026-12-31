import CoreGraphics
import Foundation

struct DailyUI: Decodable {
    let commission, pass, bag, chest, stick, oneMeter: [UInt8]
    static let standard: DailyUI = {
        let url = Bundle.module.url(forResource: "DailyUI", withExtension: "json")!
        return try! JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }()

    /// Only a manually captured healing button can be used. The position alone is
    /// never enough, since this slot can also hold a different gadget or a revive item.
    static func recover(
        _ obs: Observation, image: CGImage, gray: GrayScreen, marks: [ControlMark],
        detail: () throws -> CGImage
    ) throws -> Analysis? {
        guard obs.hasWorldAnchor, !obs.hasDialogueAnchor, obs.items.isEmpty,
            let mark = marks.first(where: { $0.role == .recovery && $0.supports(Double(gray.width) / 400) }),
            let button = mark.match(gray, item: ""), button.confidence >= 0.90,
            let ratio = try ScreenColor(image, width: gray.width).redHealthFraction()
        else { return nil }
        let box = CGRect(x: 0.431, y: 0.923, width: 0.138, height: 0.026)
        let labels = try Detector.read(detail(), in: box)
        guard let hp = healthReading(labels, bar: ratio) else { return nil }
        return .task(obs, .recovery, button, "红色生命条、当前生命值和回血图标一致", identity: hp)
    }

    static func healthReading(_ labels: [Label], bar: Double) -> String? {
        guard labels.count == 1, let label = labels.first, label.confidence >= 0.50,
            abs(label.rect.midX - 0.50) < 0.013, abs(label.rect.midY - 0.934) < 0.009,
            (0.01...0.33).contains(bar)
        else { return nil }
        let hp = Detector.clean(label.text)
        guard hp.range(of: #"^[0-9]{1,6}/[0-9]{3,6}$"#, options: .regularExpression) != nil else { return nil }
        let parts = hp.split(separator: "/").compactMap { Int($0) }
        guard parts.count == 2, parts[0] > 0, parts[1] >= 100, parts[0] * 10 <= parts[1] * 3,
            abs(Double(parts[0]) / Double(parts[1]) - bar) <= 0.055
        else { return nil }
        return hp
    }

    /// Only from the built-in cloud HUD, after trying visible loot. Each shortcut runs once per session.
    func worldAction(
        _ obs: Observation, gray: GrayScreen, settings: Settings, context: ScanContext,
        detail: () throws -> CGImage
    ) throws -> Analysis? {
        guard obs.hasWorldAnchor, obs.items.isEmpty, !obs.hasIntertitle, !obs.interactionIconVisible else { return nil }
        let w = gray.width
        if settings.basics.chests && settings.tools.walkToChest && context.chestMoves < 2,
            let match = try approach(obs, gray: gray, detail: detail)
        {
            return match
        }
        if settings.opensMail && !context.menuTried {
            let hud = Label("派蒙", 1, gray.normalized(x: Int(Double(w) * 0.038), y: 18, columns: 18, lines: 18))
            return .task(obs, .openMenu, hud, "本轮打开一次派蒙菜单，等待确认邮件入口")
        }
        func icon(_ pixels: [UInt8], x: Double, text: String) -> Label? {
            let match = gray.bestMatch(pixels, x: Int((Double(w) * x).rounded()), y: 18, tolerance: 5)
            guard match.score >= 0.80 else { return nil }
            return Label(
                text, min(1, Double(match.score)), gray.normalized(x: match.x, y: match.y, columns: 20, lines: 20))
        }
        if settings.opensPass && !context.passTried,
            let button = icon(pass, x: 0.754, text: "纪行")
        {
            return .task(obs, .openPass, button, "已匹配大世界纪行图标")
        }
        if settings.placesPot && !context.potUsed {
            guard !context.potBagTried, let button = icon(bag, x: 0.905, text: "背包") else { return nil }
            return .task(obs, .openPotBag, button, "打开背包寻找尘歌壶", identity: "尘歌壶")
        }
        if settings.tools.foodEnabled && settings.tools.openBag && context.foodReady && !context.bagTried,
            let button = icon(bag, x: 0.905, text: "背包")
        {
            return .task(obs, .openBag, button, "已匹配背包图标，等待核对食物")
        }
        return nil
    }

    /// Limit movement to one unambiguous nearby marker. Recheck after each short stick gesture.
    func approach(_ obs: Observation, gray: GrayScreen, detail: () throws -> CGImage) throws -> Analysis? {
        let w = gray.width
        let pad = gray.bestMatch(stick, x: Int(Double(w) * 0.156), y: 323, tolerance: 6)
        guard pad.score >= 0.74 else { return nil }
        var positions = [(x: Int, y: Int)]()
        for y in stride(from: 84, through: 224, by: 3) {
            for x in stride(from: Int(Double(w) * 0.29), through: Int(Double(w) * 0.71), by: 3) {
                let i = y * w + x
                guard gray.data[i] > 176, gray.data[i - 2] > 160 || gray.data[i + 2] > 160 else { continue }
                let hit = gray.bestMatch(chest, x: x, y: y, tolerance: 2)
                guard hit.score >= 0.80, !positions.contains(where: { abs($0.x - hit.x) < 9 && abs($0.y - hit.y) < 9 })
                else { continue }
                positions.append((hit.x, hit.y))
                if positions.count > 1 { return nil }
            }
        }
        guard let target = positions.first else { return nil }
        let meter = gray.bestMatch(oneMeter, x: target.x, y: target.y + 12, tolerance: 1, columns: 10)
        let distance: String
        if meter.score >= 0.84 {
            // A 1 m marker can be only four pixels tall. Keep the whole glyph including
            // the leading margin so a wider two-digit distance cannot qualify as 1 m.
            distance = "1m"
        } else {
            let area = gray.normalized(x: target.x, y: target.y + 13, columns: 42, lines: 18)
            let distances = try Detector.read(detail(), in: area)
            guard distances.count == 1, let number = distances.first, number.confidence >= 0.5,
                abs(number.rect.midX - CGFloat(target.x) / CGFloat(w)) < 0.012,
                Detector.clean(number.text).lowercased().range(of: #"^[1-8](?:m|米)$"#, options: .regularExpression)
                    != nil
            else { return nil }
            distance = number.text
        }
        let rect = gray.normalized(x: pad.x, y: pad.y, columns: 24, lines: 24)
        let heading = max(-0.85, min(0.85, (Double(target.x) / Double(w) - 0.5) * 4))
        let end = CGPoint(x: rect.midX + heading * 16 / Double(w), y: rect.midY - 0.042)
        return .task(
            obs, .walkChest, Label("宝箱 · \(distance)", Double(pad.score), rect),
            "已确认宝箱标记、距离和摇杆，只向前短推一次", identity: "chest-\(target.x / 12)", drag: end)
    }
}

/// Compact pixels used for the color of drops and the cooking gauge.
struct ScreenColor {
    let bytes: [UInt8]
    let width: Int
    let height = 400
    init(_ image: CGImage, width: Int) throws {
        self.width = width
        var raw = [UInt8](repeating: 0, count: width * 400 * 4)
        try raw.withUnsafeMutableBytes { memory in
            guard
                let context = CGContext(
                    data: memory.baseAddress, width: width, height: 400, bitsPerComponent: 8,
                    bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.noneSkipLast.rawValue)
            else { throw TouchError.invalidImage }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: 400))
        }
        bytes = raw
    }

    func rgb(_ x: Int, _ y: Int) -> (Int, Int, Int) {
        let i = 4 * (y * width + x)
        return (Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]))
    }

    func coloredIcon(_ y: Int) -> Bool {
        let x = Int(0.60 * Double(width))
        guard (10..<390).contains(y) else { return false }
        var bright = 0
        var color = 0
        var dark = 0
        for j in y - 6...y + 6 {
            for i in x - 6...x + 6 {
                let (r, g, b) = rgb(i, j)
                let hi = max(r, g, b)
                if hi > 165 { bright += 1 }
                if hi < 116 { dark += 1 }
                if hi > 152 && hi - min(r, g, b) > 42 { color += 1 }
            }
        }
        return bright >= 8 && color >= 8 && dark >= 12
    }

    /// The stamina bar at y=0.917 can also turn red. Inspect the first
    /// third of the actual HP line only, on the left of the overlaid digits.
    func redHealthFraction() -> Double? {
        let x0 = Int((Double(width) * 0.402).rounded())
        let span = Double(width) * 0.196
        var counts = [Int]()
        for y in 372...375 {
            var length = 0
            for x in x0..<(x0 + Int(span * 0.38)) {
                let (r, g, b) = rgb(x, y)
                if g > 150 && g > r + 15 && g > b + 38 { return nil }
                if r > 170 && r > g + 58 && r > b + 48 && abs(g - b) < 54 {
                    if x - x0 - length > 2 { break }
                    length += 1
                }
            }
            if length >= 3 { counts.append(length) }
        }
        guard counts.count >= 2, let high = counts.max(), let low = counts.min(), high - low < 5 else { return nil }
        let fraction = Double(high + low) * 0.5 / span
        return fraction <= 0.33 ? fraction : nil
    }

    /// For fast mode only, accept colored rarity strokes, a colored thumbnail and a dark button.
    /// No white dialogue/interaction row or yellow quest text qualifies.
    func coloredLoot(_ gray: GrayScreen, area: CGRect, skipping: [CGPoint], refineCenters: Bool = false) -> [Label] {
        let x = Int(0.623 * Double(width))
        var hits: [(label: Label, ink: Int)] = []
        for y in stride(from: Int(area.minY * 400), through: Int(area.maxY * 400), by: 2) {
            guard !skipping.contains(where: { abs(CGFloat(y) / 400 - $0.y) < 0.04 }),
                refineCenters || !hits.contains(where: { abs(CGFloat(y) / 400 - $0.label.rect.midY) < 0.04 }),
                gray.hasPickupButton(at: CGFloat(y) / 400), coloredIcon(y)
            else { continue }
            var ink = 0
            var dark = 0
            var ys = 0
            var columns = Set<Int>()
            for j in y - 6...y + 6 {
                for i in x..<x + 33 {
                    let (r, g, b) = rgb(i, j)
                    if max(r, g, b) < 132 { dark += 1 }
                    let teal = b > 171 && g > 156 && r + 47 < min(g, b)
                    let green = g > 175 && g > b + 65 && r > b + 35 && g >= r + 12
                    let violet = b > 174 && r > 121 && b > g + 45 && r > g + 15
                    if teal || green || violet {
                        ink += 1
                        ys += j
                        columns.insert((i - x) / 11)
                    }
                }
            }
            guard ink >= 34, columns.count >= 2, dark >= 125 else { continue }
            let middle = Int((Double(ys) / Double(ink)).rounded())
            guard abs(middle - y) <= 3 else { continue }
            let label = Label("彩色掉落", 1, gray.normalized(x: x + 19, y: middle, columns: 36, lines: 12))
            // A top-to-bottom search first sees only the upper strokes. For group geometry
            // keep the sample covering the most colored ink within each physical row.
            if refineCenters, let i = hits.firstIndex(where: { abs(label.rect.midY - $0.label.rect.midY) < 0.04 }) {
                if ink > hits[i].ink { hits[i] = (label, ink) }
            } else {
                hits.append((label, ink))
            }
        }
        return hits.map(\.label)
    }
}
