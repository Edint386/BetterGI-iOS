import CoreGraphics
import Foundation

/// Hangout choices can be on either side of the scene. Verify the icon beside each line,
/// then apply the selected route. A check mark is not a reason to pick a different ending.
enum Hangout {
    struct Mark: Decodable {
        let width: Int
        let pixels: [UInt8]
    }
    static let templates: [String: [Mark]] = {
        guard let url = Bundle.module.url(forResource: "HangoutMarkers", withExtension: "json"),
            let data = try? Data(contentsOf: url)
        else { return [:] }
        return (try? JSONDecoder().decode([String: [Mark]].self, from: data)) ?? [:]
    }()
    static let sides = [
        CGRect(x: 0.016, y: 0.185, width: 0.473, height: 0.60),
        CGRect(x: 0.511, y: 0.185, width: 0.473, height: 0.60),
    ]
    private static let choiceFilters = ["selected", "unselected"].flatMap { templates[$0] ?? [] }
        .compactMap(MarkerSearch.Filter.init)
    private static let skipFilters = (templates["skip"] ?? []).compactMap(MarkerSearch.Filter.init)
    private static let skipArea = CGRect(x: 0.005, y: 0.01, width: 0.235, height: 0.12)

    static func options(
        _ g: GrayScreen, image: () throws -> CGImage, ordinaryBubbles: [CGPoint]?,
        settings: Settings, layout: Layout
    ) throws -> Analysis? {
        guard settings.tools.hangout, settings.dialogueEnabled else { return nil }
        let ordinaryHeader = ordinaryBubbles != nil
        let hasChoices = MarkerSearch.possible(choiceFilters, in: g, area: sides[0].union(sides[1]),
                                               ignoring: ordinaryBubbles ?? [])
        let maySkip = !hasChoices && ordinaryBubbles?.isEmpty == true && settings.tools.skipHangout &&
            !settings.tools.selectedWords.isEmpty && MarkerSearch.possible(skipFilters, in: g, area: skipArea)
        guard hasChoices || maySkip else { return nil }
        let detail = try image()
        var obs = Observation()
        var icons = [CGPoint]()
        var potential = [Label]()
        for (i, area) in sides.enumerated() where hasChoices && g.hasEdges(in: area) {
            let words = try Detector.read(detail, in: area, vocabulary: settings.tools.selectedWords)
            for line in words where line.text.count >= 2 && (0.013...0.059).contains(line.rect.height) {
                let onLeft = i == 0
                let edge = (onLeft ? line.rect.maxX : line.rect.minX) * CGFloat(g.width)
                let y = Int((line.rect.midY * CGFloat(g.height)).rounded())
                let x = Int(edge.rounded())
                // Vision sometimes includes a heart/bullet in the text bounding box.
                // Only accept an inset icon when the adjacent end has that decoration
                // AND its pixels match. A recognized bullet alone is not an option.
                let attached = (onLeft ? line.text.last : line.text.first).map { decorations.contains($0) } ?? false
                guard let hit = icon(g, edge: x, y: y, onLeft: onLeft, allowInset:attached) else { continue }
                if icons.contains(where: { abs($0.x - hit.x) < 0.022 && abs($0.y - hit.y) < 0.027 }) {
                    return Analysis(observation: obs, action: nil, reason: "邀约行文字存在歧义")
                }
                potential.append(line)
                icons.append(hit)
            }
        }
        if potential.isEmpty {
            if maySkip {
                let words = try Detector.read(detail, in: skipArea, vocabulary: ["跳过"])
                let matches = words.filter {
                    $0.text.drop(while: { decorations.contains($0) }) == "跳过" && $0.confidence >= 0.70
                }
                if matches.count == 1, let button = matches.first,
                    !Detector.containsAny(button.text, settings.basics.pauseWords),
                    icon(
                        g, edge: Int(button.rect.minX * CGFloat(g.width)), y: Int(button.rect.midY * 400),
                        onLeft: false, keys: ["skip"], allowInset:button.text != "跳过") != nil
                {
                    obs.hasDialogueAnchor = true
                    return .task(obs, .hangoutSkip, button, "邀约跳过图标及文字已确认")
                }
            }
            if hasChoices && ordinaryHeader {
                obs.hasDialogueAnchor = true
                return Analysis(observation: obs, action: nil, reason: "发现邀约标记，等待确认选项文字")
            }
            return nil
        }
        guard ordinaryHeader || potential.count >= 2 else {
            return Analysis(observation: obs, action: nil, reason: "邀约场景证据不足，等待手动选择")
        }
        obs.hasDialogueAnchor = true
        obs.hangoutChoices = true
        obs.options = potential
        obs.markedOptions = potential
        return Detector.choose(obs, settings: settings, layout: layout)
    }

    static let decorations = Set("♥♡❤❤️•·●○◉▶▷»›◆◇✓✔")

    static func icon(
        _ g: GrayScreen, edge: Int, y: Int, onLeft: Bool,
        keys: [String] = ["selected", "unselected"], allowInset:Bool = false
    ) -> CGPoint? {
        var best: Float = 0.76
        var point: CGPoint?
        for key in keys {
            for mark in templates[key] ?? [] {
                let direction = onLeft ? 1 : -1
                var offsets = [3,8,13].map { mark.width / 2 + $0 }
                if allowInset { offsets.append(-mark.width / 2) }
                for offset in offsets {
                    let x = edge + direction * offset
                    let hit = g.bestMatch(mark.pixels, x: x, y: y, tolerance: 3, columns: mark.width)
                    if hit.score > best && (offset >= 0 || hit.score >= 0.85) {
                        best = hit.score
                        point = CGPoint(x: CGFloat(hit.x) / CGFloat(g.width), y: CGFloat(hit.y) / CGFloat(g.height))
                    }
                }
            }
        }
        return point
    }
}
