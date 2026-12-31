#if targetEnvironment(simulator)
import SwiftUI
import TouchCore

/// 只在隔离模拟器运行，用两个真实可点击区域验证落点。未收事件时绝不自行换页。
@main
struct TouchFixture: App {
    @Environment(\.scenePhase) private var phase
    @State private var resumed = false
    @State private var step = 0
    @State private var previousTap: TimeInterval?
    private let basics = ProcessInfo.processInfo.environment["TOUCH_BASIC_QA"] == "1"
    private let field = ProcessInfo.processInfo.environment["TOUCH_FIELD_QA"] == "1"
    private let batch = ProcessInfo.processInfo.environment["TOUCH_BATCH_QA"] == "1"
    private let keepList = ProcessInfo.processInfo.environment["TOUCH_KEEP_LIST_QA"] == "1"
    private let guild = ProcessInfo.processInfo.environment["TOUCH_GUILD_QA"] == "1"
    private let daily = ProcessInfo.processInfo.environment["TOUCH_DAILY_QA"] == "1"
    private let journey = ProcessInfo.processInfo.environment["TOUCH_JOURNEY_QA"] == "1"
    private let movement = ProcessInfo.processInfo.environment["TOUCH_MOVEMENT_QA"] == "1"
    private let cooking = ProcessInfo.processInfo.environment["TOUCH_COOK_QA"] == "1"
    private let resume = ProcessInfo.processInfo.environment["TOUCH_RESUME_QA"] == "1"
    private let choice = ProcessInfo.processInfo.environment["TOUCH_CHOICE_QA"] == "1"
    private let moving = ProcessInfo.processInfo.environment["TOUCH_MOVING_QA"] == "1"
    private let isDialogue = ProcessInfo.processInfo.environment["TOUCH_INNER_QA"] == "1"
    private let frames = [9420, 9421, 9432, 9423, 9424, 9419]

    func screenshot(fitting panel: CGSize) -> UIImage? {
        if journey {
            let dir = URL.documentsDirectory
            switch step {
            case 0...4:
                guard let source = UIImage(contentsOfFile:dir.appendingPathComponent("world.png").path)?.cgImage
                else { return nil }
                return UIImage(cgImage:DailyScreens.image(31+step,world:source))
            case 5, 7: return UIImage(contentsOfFile:dir.appendingPathComponent("guild.jpg").path)
            case 6: return UIImage(cgImage:DailyScreens.image(1))
            case 8, 9: return BasicScreens.image(step-2,fitting:panel)
            case 10, 11: return UIImage(cgImage:DailyScreens.image(49))
            default: return UIImage(cgImage:DailyScreens.image(43))
            }
        }
        if batch { return UIImage(contentsOfFile: URL.documentsDirectory.appendingPathComponent("batch.png").path) }
        if movement { return UIImage(contentsOfFile:URL.documentsDirectory.appendingPathComponent("movement.png").path) }
        if daily {
            if step > 0 { return UIImage(cgImage:DailyScreens.image(step)) }
            return UIImage(contentsOfFile:URL.documentsDirectory.appendingPathComponent("daily.jpg").path)
        }
        if guild {
            if step > 0 { return BasicScreens.image(min(step + 5, 8), fitting: panel) }
            return UIImage(contentsOfFile: URL.documentsDirectory.appendingPathComponent("guild.jpg").path)
        }
        if field {
            let order = resume ? [0, 3, 4] : [0, 2, 1, 3, 4, 4, 5, 6, 4]
            let name = "field-\(order[min(step, order.count - 1)]).png"
            return UIImage(contentsOfFile: URL.documentsDirectory.appendingPathComponent(name).path)
        }
        if choice {
            let image = UIImage(contentsOfFile: URL.documentsDirectory.appendingPathComponent("choice.png").path)
            guard moving else { return image }
            return image?.jpegData(compressionQuality: 0.5).flatMap { UIImage(data: $0) }
        }
        let url = URL.documentsDirectory.appendingPathComponent("IMG_\(frames[min(step, frames.count - 1)]).PNG")
        return UIImage(contentsOfFile: url.path)
    }
    var body: some Scene {
        WindowGroup {
            GeometryReader { geo in
                ZStack {
                    if cooking && step == 0 {
                        TimelineView(.periodic(from:.now,by:0.20)) { tick in
                            let position = Int(tick.date.timeIntervalSinceReferenceDate * 5) % 20
                            Image(decorative:DailyScreens.image(position < 15 ? 17 : 18), scale:1).resizable()
                        }
                    } else if (cooking && step > 0) || (movement && step > 1) {
                        Color.teal
                    } else if basics {
                        Image(uiImage: BasicScreens.image(step, fitting: geo.size)).resizable()
                    } else if choice && step == 1 {
                        Color.teal
                        Label("已收到选项点击", systemImage: "checkmark.circle.fill").foregroundStyle(.white)
                    } else if field && resume && step == 1 && !resumed {
                        Color.teal
                    } else if isDialogue || choice || field || guild || daily || movement || batch || journey {
                        if let image = screenshot(fitting: geo.size) {
                            Group {
                                if choice && moving {
                                    // 模拟云游戏压缩及 1 到 3 像素漂移，避免只验证全屏静态缓存。
                                    TimelineView(.periodic(from: .now, by: 0.18)) { context in
                                        let phase = Int(context.date.timeIntervalSinceReferenceDate / 0.18) % 7
                                        let offset = CGFloat(phase - 3) / 3
                                        Image(uiImage: image).resizable().offset(x: offset, y: offset)
                                    }
                                } else {
                                    Image(uiImage: image).resizable()
                                }
                            }
                            .overlay(alignment: .bottomTrailing) {
                                Color.black.frame(width: geo.size.width * 0.15, height: geo.size.height * 0.025)
                            }
                            if movement && step == 0 {
                                Color.black.frame(width:geo.size.width*0.247,height:geo.size.height*0.187)
                                    .position(x:geo.size.width*0.6865,y:geo.size.height*0.4975)
                            }
                            if batch && step >= (keepList ? 3 : 1) {
                                Color.black.frame(width: geo.size.width * 0.25, height: geo.size.height * 0.155)
                                    .position(x: geo.size.width * 0.69, y: geo.size.height * 0.5)
                            } else if batch && keepList && step == 2 {
                                Color.black.frame(width: geo.size.width * 0.25, height: geo.size.height * 0.063)
                                    .position(x: geo.size.width * 0.69, y: geo.size.height * 0.465)
                            }
                            if field && !resume && step == 5 {
                                // 模拟点走上方物品，保留第二行实物。
                                Color.black.frame(width: geo.size.width * 0.245, height: geo.size.height * 0.064)
                                    .position(x: geo.size.width * 0.693, y: geo.size.height * 0.465)
                            }
                            if field && step == (resume ? 2 : 8) {
                                // 最后一页仍有原始可拾取文字，但不再有大世界标识。
                                Color.black.frame(width: geo.size.width * 0.09, height: geo.size.height * 0.10)
                                    .position(x: geo.size.width * 0.045, y: geo.size.height * 0.05)
                            }
                        } else { Text("缺少本地测试帧") }
                    } else if step >= 2 {
                        Color.green
                        Label("收到了两次正确点击", systemImage: "checkmark.seal.fill")
                            .font(.title).foregroundStyle(.white).accessibilityIdentifier("verified")
                    } else if step == 0 {
                        Image(uiImage: BasicScreens.pickup(fitting: geo.size)).resizable()
                    } else if let image = try? SampleScene.image(.dialogue) {
                        Image(decorative: image, scale: 1).resizable()
                    }
                }
                .contentShape(Rectangle())
                .simultaneousGesture(DragGesture(minimumDistance:8,coordinateSpace:.local).onEnded { drag in
                    guard movement else { return }
                    let x = drag.startLocation.x / geo.size.width, y = drag.startLocation.y / geo.size.height
                    let dx = drag.translation.width / geo.size.width, dy = drag.translation.height / geo.size.height
                    let ok = step == 0 && abs(x-0.156) < 0.03 && abs(y-0.807) < 0.03 &&
                        abs(dx) < 0.045 && (-0.06 ... -0.02).contains(dy)
                    if ok { step += 1 }
                    let path = URL.documentsDirectory.appendingPathComponent("events.txt")
                    let prev = (try? String(contentsOf:path,encoding:.utf8)) ?? ""
                    try? (prev + "\(step) \(ok ? "hit" : "miss") drag \(x) \(y) delta=\(dx),\(dy)\n")
                        .write(to:path,atomically:true,encoding:.utf8)
                })
                .onTapGesture(coordinateSpace: .local) { point in
                    let x = point.x / geo.size.width, y = point.y / geo.size.height
                    let hit: Bool
                    if journey {
                        let goals: [(Double,Double)] = DailyScreens.potTargets.map { ($0.1,$0.2) } +
                            [(0.749,0.315),(0.5,0.90),(0.70,0.455),(0.17,0.91),(0.62,0.91),
                             (0.79,0.43),(0.79,0.63),(0.86,0.83)]
                        hit = goals.indices.contains(step) && abs(x-goals[step].0) < 0.040 &&
                            abs(y-goals[step].1) < 0.021
                    } else if batch {
                        let targets: [CGFloat] = keepList ? [0.414, 0.465, 0.533] : [0.414]
                        hit = targets.indices.contains(step) && abs(x - 0.668) < 0.027 &&
                            abs(y - targets[step]) < 0.012
                    } else if movement {
                        hit = step == 1 && abs(x-0.668)<0.035 && abs(y-0.465)<0.018
                    } else if cooking {
                        hit = step == 0 && abs(x-0.5)<0.05 && abs(y-0.90)<0.03
                    } else if daily {
                        hit = DailyScreens.accepts(CGPoint(x:x,y:y),index:step)
                    } else if guild {
                        if step == 0 {
                            hit = (0.663...0.735).contains(x) && (0.438...0.475).contains(y)
                        } else {
                            hit = BasicScreens.accepts(CGPoint(x: x, y: y), index: step + 5)
                        }
                    } else if field {
                        let targets: [(CGFloat, CGFloat)] = resume ? [(0.64, 0.5), (0.64, 0.533)]
                            : [(0.64, 0.5), (0.668, 0.5), (0.64, 0.5), (0.668, 0.465),
                               (0.668, 0.465), (0.668, 0.533), (0.713, 0.673), (0.85, 0.932)]
                        hit = targets.indices.contains(step) && abs(x - targets[step].0) < 0.030 &&
                            abs(y - targets[step].1) < 0.018 && (!resume || step == 0 || resumed)
                    } else if basics {
                        hit = BasicScreens.accepts(CGPoint(x: x, y: y), index: step)
                    } else if choice {
                        hit = step == 0 && (0.665...0.77).contains(x) && (0.721...0.756).contains(y)
                    } else if isDialogue {
                        let vertical = frames[min(step, frames.count - 1)] == 9432 ? 0.87...0.91 : 0.92...0.97
                        hit = step < frames.count - 1 && (0.47...0.53).contains(x) && vertical.contains(y)
                    } else {
                        hit = step == 0 ? (0.59...0.726).contains(x) && (0.456...0.539).contains(y)
                                        : step == 1 && (0.35...0.56).contains(x) && (0.77...0.90).contains(y)
                    }
                    let now = ProcessInfo.processInfo.systemUptime
                    let gap = previousTap.map { Int(1000 * (now - $0)) } ?? 0
                    previousTap = now
                    if hit { step += 1 }
                    let path = URL.documentsDirectory.appendingPathComponent("events.txt")
                    let previous = (try? String(contentsOf: path, encoding: .utf8)) ?? ""
                    let line = "\(step) \(hit ? "hit" : "miss") \(x) \(y) gap=\(gap)ms\n"
                    try? (previous + line).write(to: path, atomically: true, encoding: .utf8)
                }
            }
            .ignoresSafeArea()
            .onChange(of: phase) { _, next in
                if next == .active && resume && step == 1 { resumed = true }
            }
            .statusBarHidden()
            .persistentSystemOverlays(.hidden)
        }
    }
}
#endif
