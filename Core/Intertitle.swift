import Foundation
import CoreGraphics

/// 对应 BetterGI AutoSkipTrigger.ClickBlackGameScreen。手机再核对中央字幕和底部提示，
/// 避免把加载页、暗场、系统浮层当成可以点按的黑幕。
struct Intertitle: Decodable {
    let prompt: [UInt8]
    let width, centerY: Int
    let minScore: Float
    let darkMax: UInt8
    let minBlack, maxBlack: Double
    let continuePoint: [Double]

    static let standard: Intertitle = {
        let url = Bundle.module.url(forResource: "Intertitle", withExtension: "json")!
        return try! JSONDecoder().decode(Intertitle.self, from: Data(contentsOf: url))
    }()

    func inspect(_ gray: GrayScreen) -> Analysis? {
        let w = gray.width, h = gray.height
        // 先检验下方窄带。大多数场景在这一步就能排除。
        let x = w / 2
        guard gray.data[((centerY - 5) * w + x - width / 2)..<((centerY + 5) * w + x + width / 2)]
            .contains(where: { $0 > 120 }) else { return nil }
        let third = h / 3
        var black = 0, white = 0, left = w, right = 0, top = h, bottom = 0
        for y in third..<(2 * third) {
            let start = y * w
            for col in 0..<w {
                let pixel = gray.data[start + col]
                if pixel <= darkMax { black += 1 }
                if pixel > 175, col >= w / 12, col < w - w / 12 {
                    white += 1
                    left = min(col, left)
                    right = max(col, right)
                    top = min(y, top)
                    bottom = max(y, bottom)
                }
            }
        }
        // 给 JPEG 的黑底留出量化误差，仍按中间三分之一而非全图统计。
        let ratio = Double(black) / Double(third * w)
        guard ratio >= minBlack, ratio < maxBlack, white >= 32,
              left < x, right > x, right - left >= h / 15,
              bottom - top >= 3, bottom - top < third * 3 / 4,
              abs(left + right - w) < w / 4 else { return nil }
        let hit = gray.bestMatch(prompt, x: x, y: centerY, tolerance: 5, columns: width)
        guard hit.score >= minScore else { return nil }
        var observation = Observation()
        observation.hasIntertitle = true
        let rect = CGRect(x: Double(hit.x - width / 2) / Double(w), y: Double(hit.y - 6) / Double(h),
                          width: Double(width) / Double(w), height: 12 / Double(h))
        let target = CGPoint(x: continuePoint[0] + Double(hit.x - x) / Double(w),
                             y: continuePoint[1] + Double(hit.y - centerY) / Double(h))
        let action = Suggestion(.intertitle, label: "点击后继续", point: target, rect: rect,
                                identity: "\(left / 5),\(right / 5),\(top / 3),\(white / 30)")
        return Analysis(observation: observation, action: action, reason: "黑幕旁白 · 已确认中央白字与继续提示")
    }
}
