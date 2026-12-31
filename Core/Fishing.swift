import CoreGraphics
import Foundation

public extension ActionKind {
    /// The policy and the last check immediately before dispatch use the same bound.
    var maximumFrameAge: TimeInterval {
        switch self {
        case .cook: 0.50
        case .liftRod: 0.85
        default: Layout.standard.maxAge
        }
    }
}

public extension Settings {
    /// A fishing button can occupy the same position as an attack button.
    /// Require two different learned controls on the current aspect ratio.
    func fishingReady(on screen: CGSize) -> Bool {
        guard min(screen.width, screen.height) > 0 else { return false }
        let ratio = Double(max(screen.width, screen.height) / min(screen.width, screen.height))
        return [ControlRole.fishingHUD, .liftRod].allSatisfy { role in
            tools.learned.contains { $0.role == role && $0.supports(ratio) }
        }
    }
}

enum Fishing {
    static let noticeArea = CGRect(x: 0.32, y: 0.035, width: 0.36, height: 0.465)
    private static let messages = ["鱼儿上钩了", "鱼儿上钩啦", "鱼上钩了", "有鱼上钩了", "上钩了", "上钩啦", "上钩"]

    static func bite(_ words: [Label], layout: Layout) -> Label? {
        let rows = words.filter {
            noticeArea.contains($0.rect.middle) && abs($0.rect.midX - 0.50) <= 0.055 &&
                (0.015...0.080).contains($0.rect.height) && (0.025...0.34).contains($0.rect.width)
        }
        guard rows.count == 1, let row = rows.first, row.confidence >= layout.minConfidence,
              !words.contains(where: { Detector.containsAny($0.text, layout.sensitiveTerms) }) else { return nil }
        let key = Detector.clean(row.text).trimmingCharacters(in: CharacterSet(charactersIn: "!。"))
        return messages.contains(key) ? row : nil
    }

    static func scan(
        _ gray: GrayScreen, settings: Settings, layout: Layout, detail: () throws -> CGImage
    ) throws -> Analysis? {
        guard settings.tools.autoHook else { return nil }
        func control(_ role: ControlRole) -> Label? {
            let marks = settings.tools.learned.filter { $0.role == role && $0.supports(Double(gray.width)/400) }
            guard marks.count == 1, let button = marks[0].match(gray,item:""), button.confidence >= 0.90 else {
                return nil
            }
            return button
        }
        guard let hud = control(.fishingHUD) else { return nil }
        var obs = Observation()
        obs.pageLabels = [hud]
        // An exact idle HUD with no bite button may re-arm the next cast. A
        // transient OCR failure or a stale frame does not prove the cast ended.
        guard let button = control(.liftRod) else {
            obs.fishingIdle = true
            return Analysis(observation:obs,action:nil,reason:"钓鱼界面 · 等待提竿按钮")
        }
        guard gray.hasEdges(in: noticeArea) else {
            obs.fishingIdle = true
            return Analysis(observation:obs,action:nil,reason:"钓鱼界面 · 等待上钩提示")
        }
        let words = try Detector.read(detail(), in:noticeArea, vocabulary:messages)
        guard let prompt = bite(words,layout:layout), !prompt.rect.intersects(hud.rect) else {
            return Analysis(observation:obs,action:nil,reason:"钓鱼界面 · 未确认上钩文字")
        }
        obs.pageLabels.append(prompt)
        obs.controls = [button]
        return .task(obs,.liftRod,button,"已核对钓鱼界面、上钩提示与提竿按钮")
    }

    static func verified(_ action: Suggestion, _ obs: Observation, settings: Settings, layout: Layout) -> Bool {
        guard settings.tools.autoHook, action.kind == .liftRod, obs.taskProof == action,
              !obs.hasWorldAnchor, !obs.hasDialogueAnchor, !obs.hasIntertitle, obs.page == nil,
              !obs.fishingIdle, obs.pageLabels.count == 2, obs.controls.count == 1,
              let button = obs.controls.first, action.rect == button.rect,
              bite([obs.pageLabels[1]], layout: layout) != nil else { return false }
        return [(ControlRole.fishingHUD, obs.pageLabels[0]), (.liftRod, button)].allSatisfy { role, item in
            item.text == role.title && item.confidence >= 0.90 && role.region.contains(item.rect.middle) &&
                settings.tools.learned.contains {
                    $0.role == role && abs($0.center.x - item.rect.midX) <= 0.015 &&
                        abs($0.center.y - item.rect.midY) <= 0.015
                }
        }
    }
}
