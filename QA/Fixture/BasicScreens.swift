#if targetEnvironment(simulator)
import UIKit
import TouchCore

/// 仅供跨进程验收。页面不会自行前进，必须点中本页目标才会展示下一页。
enum BasicScreens {
    static let steps: [(title: String, button: String, x: CGFloat)] = [
        ("", "精致的宝箱", 0.66),
        ("", "调查", 0.65),
        ("传送锚点", "传送", 0.84),
        ("邮件", "全部领取", 0.16),
        ("获得物品", "点击空白区域继续", 0.5),
        ("纪行", "一键领取", 0.82),
        ("探索派遣", "全部领取", 0.17),
        ("探索派遣奖励", "再次派遣", 0.62),
        // 负例有领取字样，但不是支持的界面。
        ("活动商店", "全部领取", 0.16),
    ]

    static func accepts(_ point: CGPoint, index: Int) -> Bool {
        guard index < steps.count - 1 else { return false }
        let x = steps[index].x, y = index < 2 ? 0.50 : 0.91
        return abs(point.x - x) < 0.059 && abs(point.y - y) < 0.04
    }

    static func image(_ index: Int, fitting panel: CGSize) -> UIImage {
        draw(steps[min(index, steps.count - 1)], page: index, fitting: panel)
    }

    static func pickup(fitting panel: CGSize) -> UIImage {
        draw(("", "薄荷", 0.66), page: nil, fitting: panel)
    }

    private static func draw(_ step: (title: String, button: String, x: CGFloat),
                             page index: Int?, fitting panel: CGSize) -> UIImage {
        // The two manual-anchor scenes must use the original SampleScene canvas.
        // Render the independent menu pages for the actual panel so their text and
        // buttons do not stretch when a Duo replaces a wide-screen iPhone.
        let ratio = panel.width > panel.height && panel.height > 0 ? panel.width / panel.height : 1800.0 / 840
        let size = CGSize(width: index == 0 || index == 1 ? 1800 : (840 * ratio).rounded(), height: 840)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            let full = CGRect(origin: .zero, size: size)
            let bg = UIColor(red: 0.19, green: 0.27, blue: 0.33, alpha: 1)
            bg.setFill()
            UIBezierPath(rect: full).fill()
            if step.title.isEmpty {
                if let mock = try? SampleScene.image(.world) {
                    UIImage(cgImage: mock).draw(in: full)
                }
                bg.setFill()
                let sampleRow = CGRect(x: 996, y: 330, width: 465, height: 200)
                UIBezierPath(rect: sampleRow.applying(CGAffineTransform(scaleX: size.width / 1800, y: 1))).fill()
            }
            func text(_ value: String, x: CGFloat, y: CGFloat, button: Bool = false) {
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 32, weight: .medium), .foregroundColor: UIColor.white
                ]
                let word = value as NSString
                let measured = word.size(withAttributes: attrs)
                let center = CGPoint(x: x * size.width, y: y * size.height)
                if button {
                    UIColor(white: 0.10, alpha: 0.92).setFill()
                    UIBezierPath(roundedRect: CGRect(x: center.x - 154, y: center.y - 31,
                                                     width: 308, height: 62), cornerRadius: 31).fill()
                }
                word.draw(at: CGPoint(x: center.x - measured.width / 2, y: center.y - measured.height / 2),
                          withAttributes: attrs)
            }
            if !step.title.isEmpty {
                let modal = index == 4 || index == 7
                text(step.title, x: modal ? 0.5 : (index == 2 ? 0.8 : 0.13), y: modal ? 0.24 : 0.06)
            }
            text(step.button, x: step.x, y: step.title.isEmpty ? 0.5 : 0.91, button: true)
            if index == nil {
                UIImage(systemName: "leaf.fill")?.withTintColor(.white, renderingMode: .alwaysOriginal)
                    .draw(in: CGRect(x: step.x * size.width - 118, y: 402, width: 36, height: 36))
            }
        }
    }
}
#endif
