import UIKit
import TouchCore

/// 只使用原创几何图形和系统文字，供离线演练。
enum SampleScene {
    /// 在用户切换到游戏前，用本地演练画面触发 Vision 的首次模型加载。
    @MainActor
    static func warmUpTextRecognition() async throws {
        let warmup = try image(.choice)
        _ = try await Task.detached(priority: .userInitiated) {
            try Detector.analyze(warmup, settings: Settings())
        }.value
    }

    static func image(_ role: AnchorRole) throws -> CGImage {
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = true
        let size = CGSize(width: 1800, height: 840)
        let picture = UIGraphicsImageRenderer(size: size, format: fmt).image { context in
            let cg = context.cgContext
            let bg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
                UIColor(red: 0.12, green: 0.27, blue: 0.36, alpha: 1).cgColor,
                UIColor(red: 0.24, green: 0.51, blue: 0.48, alpha: 1).cgColor
            ] as CFArray, locations: [0, 1])!
            cg.drawLinearGradient(bg, start: .zero, end: CGPoint(x: 1800, y: 840), options: [])
            for i in 0...4 {
                cg.setStrokeColor(UIColor.white.withAlphaComponent(0.09).cgColor)
                cg.setLineWidth(3)
                cg.strokeEllipse(in: CGRect(x: 180 - 60 * i, y: 150 - 60 * i, width: 530 + 120 * i, height: 530 + 120 * i))
            }
            func text(_ string: String, _ x: Int, _ y: Int) {
                (string as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: [
                    .font: UIFont.systemFont(ofSize: 30, weight: .semibold), .foregroundColor: UIColor.white
                ])
            }
            func chip(_ x: Int, _ y: Int, _ w: Int, _ symbol: String, _ label: String) {
                UIColor(white: 0.04, alpha: 0.66).setFill()
                UIBezierPath(roundedRect: CGRect(x: x, y: y, width: w, height: 68), cornerRadius: 34).fill()
                UIImage(systemName: symbol)?.withTintColor(.white, renderingMode: .alwaysOriginal)
                    .draw(in: CGRect(x: x + 20, y: y + 16, width: 36, height: 36))
                text(label, x + 73, y + 14)
            }
            if role == .world {
                chip(85, 38, 76, "diamond.inset.filled", "")
                chip(1060, 384, 248, "leaf.fill", "薄荷")
            } else {
                chip(85, 38, 240, "play.fill", "自动播放")
                text("今天的风很轻，沿着小路往前走吧。", 645, 690)
                if role == .choice {
                    chip(1110, 410, 350, "ellipsis.bubble.fill", "现在就出发")
                    chip(1110, 506, 350, "ellipsis.bubble.fill", "再等一下")
                }
            }
        }
        guard let image = picture.cgImage else { throw TouchError.invalidImage }
        return image
    }
}
