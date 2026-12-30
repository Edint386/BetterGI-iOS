#if targetEnvironment(simulator)
import SwiftUI
import TouchCore

/// 只在隔离模拟器运行，用两个真实可点击区域验证落点。未收事件时绝不自行换页。
@main
struct TouchFixture: App {
    @State private var step = 0
    var body: some Scene {
        WindowGroup {
            GeometryReader { geo in
                ZStack {
                    if step >= 2 {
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
                    let hit = step == 0 ? (0.59...0.726).contains(x) && (0.456...0.539).contains(y)
                                        : (0.35...0.56).contains(x) && (0.77...0.90).contains(y)
                    if hit && step < 2 { step += 1 }
                    let path = URL.documentsDirectory.appendingPathComponent("events.txt")
                    let previous = (try? String(contentsOf: path, encoding: .utf8)) ?? ""
                    let line = "\(step) \(hit ? "hit" : "miss") \(x) \(y)\n"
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
