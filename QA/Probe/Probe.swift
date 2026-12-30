#if targetEnvironment(simulator)
import SwiftUI
import TouchCore

@main
struct TouchProbe: App {
    @StateObject var model = Probe()
    var body: some Scene {
        WindowGroup {
            Text(model.label).padding().task { model.begin() }
        }
    }
}

@MainActor
final class Probe: ObservableObject {
    @Published var label = "模拟器 · Poki 触屏联调"
    private let session = PhoneSession()
    private let inner = ProcessInfo.processInfo.environment["TOUCH_INNER_QA"] == "1"
    private var token = UIBackgroundTaskIdentifier.invalid
    private var started = false
    private let file = URL.documentsDirectory.appendingPathComponent("probe.txt")

    func begin() {
        guard !started else { return }
        started = true
        token = UIApplication.shared.beginBackgroundTask(withName: "QA") { [weak self] in
            Task { @MainActor in self?.session.cancel() }
        }
        do {
            var settings = Settings()
            settings.region = .fixture
            if inner {
                settings.pickupEnabled = false
                settings.choiceEnabled = false
                try "Duo QA started\n".write(to: file, atomically: true, encoding: .utf8)
                startSession(settings)
                return
            }
            for role in [AnchorRole.world, .dialogue] {
                let image = try SampleScene.image(role)
                settings.anchors[role] = try TouchCore.Anchor(role: role, center: CGPoint(x: 123.0 / 1800, y: 72.0 / 840), image: image)
            }
            try "Probe started\n".write(to: file, atomically: true, encoding: .utf8)
            // 先预热 Vision，避免把首次加载中文字库的时间记入切屏后的执行窗口。
            let config = settings
            Task {
                do {
                    try await SampleScene.warmUpTextRecognition()
                } catch {
                    receive(SessionUpdate(status: error.localizedDescription, running: false))
                    return
                }
                startSession(config)
            }
        } catch {
            receive(SessionUpdate(status: error.localizedDescription, running: false))
        }
    }

    private func startSession(_ config: Settings) {
        session.start(settings: config, armed: true, seconds: 55) { [weak self] update in
            Task { @MainActor in self?.receive(update) }
        }
    }

    func receive(_ update: SessionUpdate) {
        label = update.status
        let previous = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        let line = "\(update.frames)/\(update.sent) " + label + " " + update.diagnostics + "\n"
        try? (previous + line).write(to: file, atomically: true, encoding: .utf8)
        if !inner && update.sent == 2 { session.cancel() }
        if !update.running, token != .invalid {
            UIApplication.shared.endBackgroundTask(token)
            token = .invalid
        }
    }
}
#endif
