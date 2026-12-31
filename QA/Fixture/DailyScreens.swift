#if os(macOS) || targetEnvironment(simulator)
    import Foundation
    import CoreGraphics
    import CoreText
    import TouchCore

    /// Test-only drawings. These pages exercise the OCR path and are not templates for the detector.
    enum DailyScreens {
        typealias Word = (String, Double, Double)
        static let targets: [(ActionKind, Double, Double)] = [
            (.daily, 0.748, 0.316), (.dismissReward, 0.50, 0.90), (.closePage, 0.50, 0.90), (.rewardButton, 0.79, 0.54),
            (.selectMaterial, 0.47, 0.42), (.placeMaterial, 0.66, 0.87), (.submitMaterial, 0.68, 0.87),
            (.duration, 0.63, 0.46), (.expeditionSlot, 0.69, 0.87), (.member, 0.32, 0.61),
            (.sendExpedition, 0.70, 0.87),
            (.selectFood, 0.25, 0.44), (.useFood, 0.75, 0.90),
        ]

        static func settings() -> Settings {
            var s = Settings()
            #if targetEnvironment(simulator)
                s.region = .fixture
            #else
                s.region = .chinaCloud
            #endif
            s.choiceEnabled = true
            s.tools.dailyReward = true
            s.basics.expeditions = true
            s.basics.dismissRewards = true
            s.tools.closePages = true
            s.tools.claimAll = true
            s.tools.turnIn = true
            s.tools.turnInItems = ["薄荷"]
            s.tools.customExpedition = true
            s.tools.expeditionHours = 12
            s.tools.members = ["菲谢尔", "班尼特"]
            s.tools.food = "甜甜花酿鸡"
            s.tools.autoFood = true
            s.tools.cook = true
            return s
        }

        static func accepts(_ p: CGPoint, index: Int) -> Bool {
            guard targets.indices.contains(index) else { return false }
            let goal = targets[index]
            return abs(p.x - goal.1) < 0.052 && abs(p.y - goal.2) < 0.022
        }

        static func image(_ scene: Int) -> CGImage {
            let w = 1440
            let h = 990
            let ctx = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            ctx.setFillColor(red: 0.13, green: 0.19, blue: 0.26, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            func line(_ row: Word, button: Bool = false, size: CGFloat = 38) {
                let (title, x, y) = row
                let center = CGPoint(x: x * Double(w), y: (1 - y) * Double(h))
                let font = CTFontCreateWithName("PingFangSC-Semibold" as CFString, size, nil)
                let data = NSAttributedString(
                    string: title,
                    attributes: [
                        NSAttributedString.Key(kCTFontAttributeName as String): font,
                        NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1),
                    ])
                let word = CTLineCreateWithAttributedString(data)
                let rect = CTLineGetBoundsWithOptions(word, .useGlyphPathBounds)
                if button {
                    let box = CGRect(
                        x: center.x - max(110, rect.width * 0.5 + 34), y: center.y - 35,
                        width: max(220, rect.width + 68), height: 70)
                    ctx.setFillColor(red: 0.025, green: 0.08, blue: 0.13, alpha: 1)
                    ctx.addPath(CGPath(roundedRect: box, cornerWidth: 32, cornerHeight: 32, transform: nil))
                    ctx.fillPath()
                }
                ctx.textPosition = CGPoint(x: center.x - rect.midX, y: center.y - rect.midY)
                CTLineDraw(word, ctx)
            }
            func title(_ value: String) { line((value, 0.18, 0.072)) }
            func control(_ value: String, _ x: Double, _ y: Double) { line((value, x, y), button: true) }
            switch scene {
            case 1:
                line(("获得物品", 0.5, 0.24))
                control("点击空白处关闭", 0.5, 0.9)
            case 2:
                title("教程")
                control("点击空白处关闭", 0.5, 0.9)
            case 3:
                title("活动奖励")
                control("领取", 0.79, 0.54)
            case 4:
                title("交付物品")
                control("薄荷", 0.47, 0.42)
                line(("请选择", 0.47, 0.60))
            case 5:
                title("选择物品")
                line(("薄荷", 0.47, 0.42))
                line(("1/1", 0.47, 0.60))
                control("放入", 0.66, 0.87)
            case 6:
                title("交付物品")
                line(("薄荷", 0.47, 0.42))
                line(("1/1", 0.47, 0.60))
                control("交付", 0.68, 0.87)
            case 7, 8:
                title("探索派遣")
                control("4小时", 0.28, 0.46)
                control("12小时", 0.63, 0.46)
                control("选择角色", 0.69, 0.87)
            case 9:
                title("角色选择")
                control("菲谢尔", 0.32, 0.35)
                line(("派遣中", 0.71, 0.35))
                control("班尼特", 0.32, 0.61)
            case 10:
                title("探索派遣")
                line(("班尼特", 0.70, 0.29))
                line(("12小时", 0.70, 0.51))
                control("派遣", 0.70, 0.87)
            case 11:
                title("食物")
                control("甜甜花酿鸡", 0.25, 0.44)
            case 12:
                title("食物")
                line(("甜甜花酿鸡", 0.75, 0.32))
                control("使用", 0.75, 0.9)
            case 14:
                title("活动奖励")
                control("领取", 0.79, 0.54)
                line(("自选奖励", 0.46, 0.47))
            case 15:
                title("食物")
                line(("甜甜花酿鸡", 0.75, 0.32))
                line(("选择数量", 0.5, 0.43))
                control("使用", 0.75, 0.90)
            case 16:
                title("交付物品")
                line(("薄荷", 0.47, 0.42))
                line(("2/2", 0.47, 0.6))
                control("交付", 0.68, 0.87)
            case 17, 18:
                title("手动烹饪")
                control("停止", 0.5, 0.90)
                ctx.setFillColor(red: 1, green: 0.89, blue: 0.4, alpha: 1)
                ctx.fill(CGRect(x: 490, y: 304, width: 460, height: 22))
                ctx.setFillColor(red: 1, green: 0.75, blue: 0.25, alpha: 1)
                ctx.fill(CGRect(x: 658, y: 304, width: 124, height: 22))
                if scene == 18 {
                    ctx.setFillColor(gray: 1, alpha: 1)
                    ctx.fill(CGRect(x: 685, y: 290, width: 18, height: 52))
                }
            case 19:
                title("邮件")
                control("全部领取", 0.17, 0.91)
            case 20:
                title("纪行")
                control("一键领取", 0.82, 0.91)
            case 21:
                title("背包")
                line(("使用", 0.75, 0.9))
                line(("未知物品", 0.75, 0.30))
            case 22:
                title("角色介绍")
                control("确认", 0.5, 0.88)
            case 23:
                title("冒险等阶")
                line(("生日", 0.3, 0.33))
                control("邮件", 0.10, 0.71)
            case 24:
                line(("8.2", 0.73, 0.89))
                line(("12.0", 0.645, 0.914))
            case 25:
                line(("7.2", 0.73, 0.89))
                line(("11.0", 0.645, 0.914))
            case 26...29:
                if scene != 29 {
                    ctx.setFillColor(gray: 1, alpha: 1)
                    ctx.fill(CGRect(x: 447, y: 72, width: 32, height: 10))
                    ctx.fill(CGRect(x: 458, y: 61, width: 10, height: 32))
                }
                ctx.setFillColor(gray: 0.09, alpha: 1)
                ctx.fill(CGRect(x: 579, y: 60, width: 282, height: 11))
                ctx.setFillColor(red: scene == 27 ? 0.3 : 0.96, green: scene == 27 ? 0.93 : 0.30, blue: 0.30, alpha: 1)
                ctx.fill(CGRect(x: 579, y: 60, width: 56, height: 11))
                line((scene == 28 ? "8000/10000" : "2000/10000", 0.50, 0.934), size: 18)
            case 30:
                line(("两边都放着不管",0.278,0.45))
                line(("试试别的办法",0.736,0.56))
            default:
                title("活动商店")
                control("领取", 0.79, 0.54)
                control("购买", 0.79, 0.72)
            }
            return ctx.makeImage()!
        }
    }
#endif
