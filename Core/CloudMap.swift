import Foundation
import CoreGraphics

/// 只在确认为地图之后使用。以 Duo 触屏列表的图标列和文字列为准。
struct CloudMap: Decodable {
    let plus, minus, statue, statueWord, waypoint, pin, go: [UInt8]
    struct Symbol: Decodable {
        let name: String
        let columns: Int
        let pixels: [UInt8]
    }

    static let standard: CloudMap = {
        let url = Bundle.module.url(forResource: "CloudMap", withExtension: "json")!
        return try! JSONDecoder().decode(CloudMap.self, from: Data(contentsOf: url))
    }()

    static let symbols: [Symbol] = {
        let url = Bundle.module.url(forResource: "MapIcons", withExtension: "json")!
        return try! JSONDecoder().decode([Symbol].self, from: Data(contentsOf: url))
    }()

    static let listArea = CGRect(x: 0.66, y: 0.12, width: 0.31, height: 0.745)

    func isMap(_ gray: GrayScreen) -> Bool {
        let x = Int((Double(gray.width) * 0.031).rounded())
        return gray.score(plus, x: x, y: 164, tolerance: 3) >= 0.76 &&
            gray.score(minus, x: x, y: 236, tolerance: 3) >= 0.76
    }

    private enum TravelButton {
        case absent, incomplete, confirmed(Label)
    }

    private func travelButton(_ gray: GrayScreen) -> TravelButton {
        let width = Double(gray.width)
        let pinHit = gray.bestMatch(pin, x: Int((width * 0.708).rounded()), y: 373, tolerance: 3)
        let goHit = gray.bestMatch(go, x: Int((width * 0.85).rounded()), y: 373, tolerance: 3, columns: 24)
        if pinHit.score < 0.78 && goHit.score < 0.79 { return .absent }
        guard pinHit.score >= 0.78, goHit.score >= 0.79, abs(goHit.y - pinHit.y) <= 3 else {
            return .incomplete
        }
        let rect = gray.normalized(x: goHit.x, y: goHit.y, columns: 24, lines: 12)
        return .confirmed(Label("传送", min(1, Double(goHit.score)), rect))
    }

    /// Some other panels share the zoom controls. Confirm the travel button or the
    /// complete list entry before ruling out a rewards or expedition page.
    func hasTravelControls(_ gray: GrayScreen) -> Bool {
        switch travelButton(gray) {
        case .confirmed: return true
        case .incomplete: return false
        case .absent: return topStatue(gray, x: Int((Double(gray.width) * 0.643).rounded())) != nil
        }
    }

    /// 地图上的图钉和列表里的同名按钮可能同时可见。优先核验右侧详情栏。
    func scan(_ gray: GrayScreen, settings: Settings, layout: Layout,
              detailImage: () throws -> CGImage) throws -> Observation {
        var obs = Observation()
        let w = CGFloat(gray.width), h = CGFloat(gray.height)
        switch travelButton(gray) {
        case .absent: break
        case .incomplete: return obs
        case .confirmed(let button):
            let title = gray.bestMatch(waypoint, x: Int((w * 0.757).rounded()), y: 13, tolerance: 3, columns: 46)
            if title.score >= 0.79 {
                obs.verifiedWaypoint = true
                obs.pageLabels = [Label("传送锚点", min(1, Double(title.score)),
                                        CGRect(x: 0.716, y: 0.016, width: 0.084, height: 0.038))]
            } else {
                let roi = CGRect(x: 0.71, y: 0.003, width: 0.24, height: 0.062)
                obs.pageLabels = try Detector.read(detailImage(), in: roi, vocabulary: PageActions.titleWords)
            }
            // 特殊传送点的详情标题会使用地点名。地图刻度、定位图标、传送字形及标题均须成立。
            let titles = obs.pageLabels.filter { $0.text.count > 1 && $0.confidence >= layout.minConfidence }
            guard titles.count == 1, let label = titles.first, label.rect.minX < 0.76,
                  !Detector.containsAny(label.text, ["标记","任务","追踪","取消"] + PageActions.prohibited)
            else { return Observation() }
            obs.verifiedMapPanel = true
            obs.page = .waypoint
            obs.controls = [button]
            return obs
        }

        guard settings.basics.selectTeleportPoint, gray.hasEdges(in: Self.listArea) else { return obs }
        let x = Int((w * 0.643).rounded())
        // 已有图标和完整字形的神像可直接定位。若上方可能有其他行，仍读列表决定顺序。
        if let row = topStatue(gray, x: x) {
            obs.mapChoices = [MapChoice(marker: "StatueOfTheSeven", label: row)]
            obs.page = .mapList
            return obs
        }
        let labels = try Detector.read(detailImage(), in: Self.listArea, vocabulary: ["传送锚点", "七天神像"])
        for label in labels where Self.validRow(label, threshold: layout.minConfidence) {
            let y = Int((label.rect.midY * h).rounded())
            let marker: String?
            if Self.statueName(label.text) {
                // 神像图标在手机列表上是完整圆形，和桌面端的窄模板不同。
                let hit = gray.bestMatch(statue, x: x, y: y, tolerance: 3, columns: 16)
                let text = gray.bestMatch(statueWord, x: x + 31, y: y, tolerance: 3, columns: 42)
                marker = hit.score >= 0.79 && text.score >= 0.77 ? "StatueOfTheSeven" : nil
            } else {
                marker = Self.symbol(gray, x: x, y: y, text: label.text)
            }
            if let marker {
                obs.mapChoices.append(MapChoice(marker: marker, label: label))
            }
        }
        if !obs.mapChoices.isEmpty { obs.page = .mapList }
        return obs
    }

    private func topStatue(_ gray: GrayScreen, x: Int) -> Label? {
        let hits = gray.columnHits(statue, columns: 16, column: x, range: 48...338, threshold: 0.79)
        guard let hit = hits.first else { return nil }
        let text = gray.bestMatch(CloudInteractions.standard.statueIce, x: hit.x + 40, y: hit.y,
                                  tolerance: 2, columns: 60)
        guard text.score >= 0.80, gray.trailingGap(x: text.x + 31, y: text.y) else { return nil }
        // 游戏候选项之间的间距约为 28 像素。上方有深色标签栏或白色字形时不抢先选神像。
        if hit.y > 68 {
            for y in 48..<(hit.y - 15) {
                let start = y * gray.width + hit.x + 11
                var ink = 0
                for i in start..<(start + 24) where gray.data[i] > 182 && gray.data[i - 2] < 128 { ink += 1 }
                if ink >= 3 { return nil }
            }
        }
        return Label("七天神像-冰", min(1, Double(min(hit.score,text.score))),
                     gray.normalized(x: text.x, y: text.y, columns: 60, lines: 12))
    }

    private static func statueName(_ name: String) -> Bool {
        name == "七天神像" || name.hasPrefix("七天神像-") || name.hasPrefix("七天神像·")
    }

    private static func validRow(_ label: Label, threshold: Double) -> Bool {
        let name = label.text
        return name.count >= 2 && label.confidence >= threshold &&
            (0.65...0.68).contains(label.rect.minX) && (0.014...0.050).contains(label.rect.height) &&
            listArea.contains(label.rect.middle) &&
            !Detector.containsAny(name, PageActions.prohibited + ["标记", "任务", "追踪", "删除", "取消"])
    }

    static func symbol(_ gray: GrayScreen, x: Int, y: Int, text: String) -> String? {
        let isWaypoint = text == "传送锚点" || text.hasPrefix("传送锚点-")
        // 上游图标做灰度缩放。未知行、多个类别同时命中、锚点文字与图标不一致都跳过。
        var found = [String:Float]()
        for icon in symbols where icon.name != "StatueOfTheSeven" {
            if (icon.name == "TeleportWaypoint") != isWaypoint { continue }
            let m = gray.bestMatch(icon.pixels, x: x, y: y, tolerance: 3, columns: icon.columns)
            if m.score >= 0.88 { found[icon.name] = max(m.score,found[icon.name] ?? 0) }
        }
        return resolve(found,text:text)
    }

    static func resolve(_ scores: [String:Float], text: String) -> String? {
        let portable = "PortableWaypoint", pot = "SubSpaceWaypoint"
        let caption = Detector.clean(text)
        let specific: String? = caption.hasPrefix("口袋锚点") || caption.hasPrefix("便携锚点") ? portable :
            (caption.hasPrefix("洞天锚点") ? pot : nil)
        if scores.count == 1 {
            guard specific == nil || scores.keys.first == specific else { return nil }
            return scores.keys.first
        }
        guard scores.count == 2, let p = scores[portable], let q = scores[pot] else { return nil }
        if let specific {
            // A very strong contradictory icon is not resolved by trusting the text alone.
            guard (scores[specific] ?? 0) + 0.025 >= max(p,q) else { return nil }
            return specific
        }
        guard max(p,q) >= 0.97 && abs(p-q) >= 0.025 else { return nil }
        return p > q ? portable : pot
    }

    static func topChoice(_ choices: [MapChoice], threshold: Double) -> Label? {
        let valid = choices.filter { choice in
            validRow(choice.label, threshold: threshold) &&
                symbols.contains { $0.name == choice.marker } &&
                (choice.marker == "StatueOfTheSeven") == statueName(choice.label.text)
        }.sorted { $0.label.rect.midY < $1.label.rect.midY }
        guard let first = valid.first,
              !valid.dropFirst().contains(where: { abs($0.label.rect.midY - first.label.rect.midY) < 0.024 })
        else { return nil }
        return first.label
    }
}

struct MapChoice: Sendable {
    let marker: String
    let label: Label
}
