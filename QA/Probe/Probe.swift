#if targetEnvironment(simulator)
import SwiftUI
import TouchCore

@main
struct TouchProbe: App {
    @Environment(\.scenePhase) private var phase
    @StateObject var model = Probe()
    var body: some Scene {
        WindowGroup {
            Group {
                if model.showTimings && !model.responses.entries.isEmpty {
                    NavigationStack { ResponseHistoryView(history: model.responses, frames: model.frames) }
                } else {
                    Text(model.label).padding()
                }
            }.task { model.begin() }
                .onChange(of: phase) { _, next in model.visibility(next) }
        }
    }
}

@MainActor
final class Probe: ObservableObject {
    @Published var label = "模拟器 · Poki 触屏联调"
    let showTimings = ProcessInfo.processInfo.environment["TOUCH_TIMINGS_QA"] == "1"
    @Published private(set) var responses = ResponseHistory()
    @Published private(set) var frames = 0
    private let session = PhoneSession()
    private let basics = ProcessInfo.processInfo.environment["TOUCH_BASIC_QA"] == "1"
    private let field = ProcessInfo.processInfo.environment["TOUCH_FIELD_QA"] == "1"
    private let batch = ProcessInfo.processInfo.environment["TOUCH_BATCH_QA"] == "1"
    private let guild = ProcessInfo.processInfo.environment["TOUCH_GUILD_QA"] == "1"
    private let daily = ProcessInfo.processInfo.environment["TOUCH_DAILY_QA"] == "1"
    private let journey = ProcessInfo.processInfo.environment["TOUCH_JOURNEY_QA"] == "1"
    private let movement = ProcessInfo.processInfo.environment["TOUCH_MOVEMENT_QA"] == "1"
    private let cooking = ProcessInfo.processInfo.environment["TOUCH_COOK_QA"] == "1"
    private let resume = ProcessInfo.processInfo.environment["TOUCH_RESUME_QA"] == "1"
    private var activeSettings: Settings?
    private var switchedOut = false
    private let choice = ProcessInfo.processInfo.environment["TOUCH_CHOICE_QA"] == "1"
    private let inner = ProcessInfo.processInfo.environment["TOUCH_INNER_QA"] == "1"
    private var token = UIBackgroundTaskIdentifier.invalid
    private var started = false
    private let file = URL.documentsDirectory.appendingPathComponent("probe.txt")

    func begin() {
        guard !started else { return }
        started = true
        if ProcessInfo.processInfo.environment["TOUCH_SETUP_QA"] == "1" {
            Task { await ReadinessProbe.run() }
            return
        }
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
            if batch {
                settings.dialogueEnabled = false
                settings.pickupEnabled = true
                settings.tools.lootMode = .batch
            } else if movement || cooking {
                settings.dialogueEnabled=false
                settings.pickupEnabled=false
                settings.basics.chests=movement
                settings.tools.walkToChest=movement
                settings.tools.cook=cooking
            } else if journey {
                settings = try DailyScreens.fishingSettings()
                try DailyScreens.installGift(in: &settings)
                settings.tools.pot = .enter
                settings.tools.placePot = true
                settings.tools.dailyReward = true
                settings.basics.expeditions = true
                settings.basics.redispatch = true
                settings.basics.dismissRewards = true
            } else if daily {
                settings = DailyScreens.settings()
            } else if field || guild {
                settings.choiceEnabled = true
                settings.tools.extraInteractions = field
                settings.basics.chests = true
                settings.basics.investigate = true
                settings.basics.teleport = true
                settings.basics.mail = true
                settings.basics.expeditions = true
                settings.basics.redispatch = true
                settings.basics.dismissRewards = true
                activeSettings = settings
            } else if choice {
                settings.pickupEnabled = false
                settings.choiceEnabled = true
            } else {
                // The receiver stretches the synthetic 1800×840 scene to the active
                // simulator panel. Calibrate this manual path at that same aspect.
                guard let screen = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                    .first?.screen.nativeBounds.size else { throw TouchError.invalidGeometry }
                let size = CGSize(width: max(screen.width, screen.height), height: min(screen.width, screen.height))
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                format.opaque = true
                let renderer = UIGraphicsImageRenderer(size: size, format: format)
                settings.useCloudWorld = false
                settings.innerScreenPreset = false
                for role in [AnchorRole.world, .dialogue] {
                    let scene = try SampleScene.image(role)
                    guard let image = renderer.image(actions: { _ in
                        UIImage(cgImage: scene).draw(in: CGRect(origin: .zero, size: size))
                    }).cgImage else { throw TouchError.invalidImage }
                    settings.anchors[role] = try TouchCore.Anchor(role: role, center: CGPoint(x: 123.0 / 1800, y: 72.0 / 840), image: image)
                }
            }
            if basics {
                settings.pickupEnabled = false
                settings.dialogueEnabled = false
                settings.basics.chests = true
                settings.basics.investigate = true
                settings.basics.teleport = true
                settings.basics.mail = true
                settings.basics.battlePass = true
                settings.basics.expeditions = true
                settings.basics.redispatch = true
                settings.basics.dismissRewards = true
            }
            try "Probe started\n".write(to: file, atomically: true, encoding: .utf8)
            // 先预热 Vision，避免把首次加载中文字库的时间记入切屏后的执行窗口。
            let config = settings
            Task {
                do {
                    try await SampleScene.warmUpTextRecognition()
                } catch is TextRecognitionFailure {
                    // 跟正式版一致，预热失败时仍可运行模板识别，后续 OCR 从新画面重试。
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

    func visibility(_ phase: ScenePhase) {
        guard resume else { return }
        session.setAssistantVisible(phase != .background)
        if phase == .background { switchedOut = true }
        if phase == .active, switchedOut, var config = activeSettings {
            config.basics.chests = false
            session.configure(config)
            let previous = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
            try? (previous + "QA 返回助手，已关闭宝箱开关\n").write(to: file, atomically: true, encoding: .utf8)
        }
    }

    private func startSession(_ config: Settings) {
        session.start(settings: config, armed: true) { [weak self] update in
            Task { @MainActor in self?.receive(update) }
        }
    }

    func receive(_ update: SessionUpdate) {
        label = update.status
        if showTimings {
            frames = update.frames
            responses = update.responses
        }
        let previous = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        var line = "\(update.frames)/\(update.sent) " + label + " " + update.diagnostics
        if label.hasPrefix("已发送"), let latest = update.responses.entries.first,
           let dispatch = latest.deliveryMS {
            line += " [计时 #\(latest.id) \(latest.readMS)+\(latest.analysisMS)+\(dispatch)=\(latest.totalMS)ms]"
        }
        line += "\n"
        try? (previous + line).write(to: file, atomically: true, encoding: .utf8)
        if !field && !guild && !choice && !inner && !basics && !daily && !movement && !cooking && !batch && !journey && update.sent == 2 { session.cancel() }
        if !update.running, token != .invalid {
            UIApplication.shared.endBackgroundTask(token)
            token = .invalid
        }
    }
}
#endif
