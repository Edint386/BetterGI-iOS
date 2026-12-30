#if targetEnvironment(simulator)
import SwiftUI
import TouchCore

/// 只在隔离模拟器运行，用两个真实可点击区域验证落点。未收事件时绝不自行换页。
@main
struct TouchFixture: App {
    @State private var step = 0
    @State private var previousTap: TimeInterval?
    private let basics = ProcessInfo.processInfo.environment["TOUCH_BASIC_QA"] == "1"
    private let choice = ProcessInfo.processInfo.environment["TOUCH_CHOICE_QA"] == "1"
    private let moving = ProcessInfo.processInfo.environment["TOUCH_MOVING_QA"] == "1"
    private let isDialogue = ProcessInfo.processInfo.environment["TOUCH_INNER_QA"] == "1"
    private let frames = [9420, 9421, 9432, 9423, 9424, 9419]

    func screenshot() -> UIImage? {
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
                    if basics {
                        Image(uiImage: BasicScreens.image(step)).resizable()
                    } else if choice && step == 1 {
                        Color.teal
                        Label("已收到选项点击", systemImage: "checkmark.circle.fill").foregroundStyle(.white)
                    } else if isDialogue || choice {
                        if let image = screenshot() {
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
                        } else { Text("缺少本地测试帧") }
                    } else if step >= 2 {
                        Color.green
                        Label("收到了两次正确点击", systemImage: "checkmark.seal.fill")
                            .font(.title).foregroundStyle(.white).accessibilityIdentifier("verified")
                    } else if let image = try? SampleScene.image(step == 0 ? .world : .dialogue) {
                        Image(decorative: image, scale: 1).resizable()
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture(coordinateSpace: .local) { point in
                    let x = point.x / geo.size.width, y = point.y / geo.size.height
                    let hit: Bool
                    if basics {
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
            .statusBarHidden()
            .persistentSystemOverlays(.hidden)
        }
    }
}
#endif
