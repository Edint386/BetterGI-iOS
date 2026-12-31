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

        static let potTargets: [(ActionKind, Double, Double)] = [
            (.openPotBag, 0.905, 0.045), (.gadgetsTab, 0.57, 0.09), (.selectPot, 0.25, 0.42),
            (.placePot, 0.81, 0.90), (.potTravel, 0.686, 0.50),
        ]

        static func potSettings() -> Settings {
            var s = Settings()
            #if targetEnvironment(simulator)
                s.region = .fixture
            #else
                s.region = .chinaCloud
            #endif
            s.pickupEnabled = false
            s.dialogueEnabled = false
            s.tools.pot = .enter
            s.tools.placePot = true
            return s
        }

        static func image(_ scene: Int, world: CGImage? = nil) -> CGImage {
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
            case 31, 35, 36, 37, 38, 39:
                if let world { ctx.draw(world, in: CGRect(x: 0, y: 0, width: w, height: h)) }
                ctx.setFillColor(red: 0.28, green: 0.35, blue: 0.44, alpha: 1)
                ctx.fill(CGRect(x: 797, y: 290, width: 386, height: 412))
                ctx.setFillColor(gray: 0, alpha: 1)
                ctx.fill(CGRect(x: 1210, y: 0, width: 230, height: 36))
                if scene != 31 {
                    ctx.addPath(CGPath(roundedRect: CGRect(x: 834, y: 467, width: 330, height: 56),
                                       cornerWidth: 27, cornerHeight: 27, transform: nil))
                    ctx.fillPath()
                    if scene != 38 {
                        ctx.setFillColor(gray: 1, alpha: 1)
                        ctx.fillEllipse(in: CGRect(x: 852, y: 483, width: 24, height: 24))
                    }
                    let text = scene == 37 ? "离开尘歌壶" : (scene == 39 ? "进入尘歌壶活动" : "进入尘歌壶")
                    line((text, 0.688, 0.5), size: 36)
                }
            case 32:
                title("背包")
                line(("小道具", 0.57, 0.09))
            case 33:
                title("小道具")
                line(("尘歌壶", 0.25, 0.42))
            case 34, 40, 41:
                title("小道具")
                line((scene == 40 ? "捕风瓶" : "尘歌壶", 0.78, 0.32))
                control("放置", 0.81, 0.90)
                if scene == 41 { line(("确认购买",0.45,0.53)) }
            case 42...48:
                if scene != 46 {
                    ctx.setFillColor(gray: 1, alpha: 1)
                    ctx.fillEllipse(in: CGRect(x: 92, y: 887, width: 46, height: 46))
                    ctx.setFillColor(gray: 0.08, alpha: 1)
                    ctx.fill(CGRect(x: 109, y: 890, width: 10, height: 32))
                }
                if scene != 42 && scene != 45 {
                    ctx.setFillColor(red: 0.96, green: 0.80, blue: 0.46, alpha: 1)
                    ctx.fillEllipse(in: CGRect(x: 1198, y: 130, width: 80, height: 80))
                    ctx.setFillColor(gray: 0.12, alpha: 1)
                    ctx.setLineWidth(8)
                    ctx.setStrokeColor(gray: 0.12, alpha: 1)
                    ctx.strokeEllipse(in: CGRect(x: 1221, y: 151, width: 32, height: 32))
                    ctx.fill(CGRect(x: 1245, y: 159, width: 8, height: 36))
                }
                switch scene {
                case 43,45,46: line(("鱼儿上钩了",0.50,0.256))
                case 44: line(("提高上钩概率",0.50,0.256))
                case 47: line(("鱼儿上钩了",0.50,0.256)); line(("确认",0.50,0.40))
                case 48: line(("鱼儿上钩了",0.50,0.256)); line(("鱼儿上钩了",0.50,0.37))
                default: break
                }
            case 49...54:
                title(scene == 50 ? "活动商店" : "活动奖励")
                if scene == 51 { line(("需购买",0.47,0.31)) }
                if scene == 52 { line(("已领取",0.54,0.43)) }
                if scene == 53 { title("领取条件") }
                if scene == 54 { line(("确认",0.5,0.85)) }
                for row in [0.43,0.63] {
                    let x = 1440.0 * 0.79, y = 990.0 * (1 - row)
                    ctx.setFillColor(red:1,green:0.84,blue:0.42,alpha:1)
                    ctx.fill(CGRect(x:x-21,y:y-19,width:42,height:26))
                    ctx.fill(CGRect(x:x-24,y:y+10,width:48,height:7))
                    ctx.setFillColor(red:0.84,green:0.09,blue:0.12,alpha:1)
                    ctx.fill(CGRect(x:x-4,y:y-19,width:8,height:36))
                }
            default:
                title("活动商店")
                control("领取", 0.79, 0.54)
                control("购买", 0.79, 0.72)
            }
            return ctx.makeImage()!
        }

        static func fishingSettings() throws -> Settings {
            var s = potSettings()
            s.tools.pot = .off
            s.tools.placePot = false
            s.tools.autoHook = true
            let scene = image(43)
            for (role, point) in [(ControlRole.fishingHUD, CGPoint(x: 0.080, y: 0.080)),
                                  (.liftRod, CGPoint(x: 0.86, y: 0.83))] {
                s.tools.save(try ControlMark(role: role, center: point, image: scene))
            }
            return s
        }

        static func installGift(in s: inout Settings) throws {
            s.tools.claimAll = true
            s.tools.claimGifts = true
            s.tools.save(try ControlMark(role: .claimGift, center:CGPoint(x:0.79,y:0.43),
                                         image:image(49),item:"活动奖励"))
        }
    }
#endif
