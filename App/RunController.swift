import BackgroundTasks
import SwiftUI
import TouchCore

@MainActor
final class RunController: ObservableObject {
    @Published var settings: Settings {
        didSet {
            if let data = try? JSONEncoder().encode(settings) {
                UserDefaults.standard.set(data, forKey: "touch.preferences.v1")
            }
        }
    }
    @Published private(set) var state = SessionUpdate(status: "等待开始", running: false)
    @Published private(set) var armed = false
    @Published private(set) var recent: [String] = []
    @Published private(set) var duration = 0
    private let identifier = (Bundle.main.bundleIdentifier ?? "com.edint.BetterGITouch") + ".session.scan"
    private var session: PhoneSession?
    private var background = UIBackgroundTaskIdentifier.invalid
    private var continued: BGTask?
    private var registered = false
    private var pending = false
    private var warmed = false
    private var requestID = UUID()
    private var wasInBackground = false

    init() {
        let saved = UserDefaults.standard.data(forKey: "touch.preferences.v1")
        settings = saved.flatMap { try? JSONDecoder().decode(Settings.self, from: $0) } ?? Settings()
        #if !targetEnvironment(simulator)
        if #available(iOS 26, *) {
            registered = BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main) { [weak self] task in
                Task { @MainActor in
                    guard let self, self.pending, let job = task as? BGContinuedProcessingTask else {
                        task.setTaskCompleted(success: false)
                        return
                    }
                    self.pending = false
                    self.continued = job
                    job.progress.totalUnitCount = Int64(self.settings.seconds)
                    job.expirationHandler = { [weak self] in
                        Task { @MainActor in self?.stop("系统已结束后台任务") }
                    }
                    self.begin(duration: self.settings.seconds)
                }
            }
        }
        #endif
    }

    var innerScreen: Bool {
        settings.innerScreenPreset && UIApplication.shared.connectedScenes.compactMap {
            ($0 as? UIWindowScene)?.screen.nativeBounds.size
        }.contains(where: Layout.supportsInnerScreen)
    }

    var dialogueReady: Bool {
        settings.dialogueEnabled && (innerScreen || settings.anchors[.dialogue] != nil)
    }

    var canTap: Bool {
        (settings.pickupEnabled && settings.anchors[.world] != nil) || dialogueReady
    }

    var unmarked: [AnchorRole] {
        var required = [AnchorRole]()
        if settings.pickupEnabled { required.append(.world) }
        if settings.dialogueEnabled && !innerScreen {
            required.append(.dialogue)
            if settings.choiceEnabled { required.append(.choice) }
        }
        return required.filter { settings.anchors[$0] == nil }
    }

    func start(armed: Bool) {
        guard !state.running, settings.pickupEnabled || settings.dialogueEnabled,
              !armed || canTap else { return }
        self.armed = armed
        recent.removeAll()
        wasInBackground = false
        requestID = UUID()
        let id = requestID
        let needsText = (settings.pickupEnabled && (!armed || settings.anchors[.world] != nil))
            || (settings.dialogueEnabled && (!innerScreen || settings.choiceEnabled))
        if needsText && !warmed {
            state = SessionUpdate(status: "正在加载本机文字识别，请先留在助手页面")
            Task { [weak self] in
                do {
                    try await SampleScene.warmUpTextRecognition()
                    guard let self, self.requestID == id, self.state.running else { return }
                    self.warmed = true
                    if UIApplication.shared.applicationState == .active {
                        self.requestTime(id)
                    } else {
                        self.stop("文字识别已就绪，请回到前台重新开始")
                    }
                } catch {
                    guard let self, self.requestID == id else { return }
                    self.stop("文字识别加载失败：" + error.localizedDescription)
                }
            }
        } else {
            requestTime(id)
        }
    }

    private func requestTime(_ id: UUID) {
        state = SessionUpdate(status: "正在申请本轮运行时间")
        #if !targetEnvironment(simulator)
        if #available(iOS 26, *), registered {
            let request = BGContinuedProcessingTaskRequest(identifier: identifier,
                                                          title: "触屏助手", subtitle: armed ? "游戏内识别与点击" : "仅观察游戏画面")
            request.strategy = .fail
            pending = true
            do {
                try BGTaskScheduler.shared.submit(request)
                Task { [weak self] in
                    try? await Task.sleep(for: .seconds(5))
                    if let self, self.requestID == id, self.pending { self.stop("系统未开始后台任务，请重试") }
                }
            } catch {
                pending = false
                state = SessionUpdate(status: "系统未允许本次后台任务，请检查后台刷新和低电量模式。", running: false)
            }
            return
        }
        #endif
        background = UIApplication.shared.beginBackgroundTask(withName: "游戏短时观察") { [weak self] in
            Task { @MainActor in self?.stop("系统后台时间已用完") }
        }
        guard background != .invalid else {
            state = SessionUpdate(status: "没有可用的后台运行时间", running: false)
            return
        }
        begin(duration: min(20, settings.seconds))
    }

    private func begin(duration: Int) {
        self.duration = duration
        let worker = PhoneSession()
        session = worker
        var current = settings
        if armed {
            current.pickupEnabled = settings.pickupEnabled && settings.anchors[.world] != nil
            current.dialogueEnabled = dialogueReady
            current.choiceEnabled = settings.choiceEnabled && (innerScreen || settings.anchors[.choice] != nil)
        }
        worker.start(settings: current, armed: armed, seconds: duration) { [weak self, weak worker] update in
            Task { @MainActor in
                guard let self, let worker, self.session === worker else { return }
                self.receive(update)
            }
        }
    }

    private func receive(_ update: SessionUpdate) {
        state = update
        if recent.first != update.status { recent.insert(update.status, at: 0) }
        if recent.count > 12 { recent.removeLast() }
        if #available(iOS 26, *), let job = continued as? BGContinuedProcessingTask {
            job.progress.completedUnitCount = Int64(min(duration, update.elapsed))
        }
        if !update.running { finish(success: update.status == "本轮已结束") }
    }

    func sceneChanged(_ phase: ScenePhase) {
        if phase == .background { wasInBackground = true }
        if phase == .active && wasInBackground && state.running { stop("已返回助手，自动停止") }
    }

    func stop(_ reason: String = "已手动停止") {
        requestID = UUID()
        session?.cancel()
        if pending { BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: identifier) }
        state.status = reason
        state.running = false
        finish(success: false)
    }

    private func finish(success: Bool) {
        pending = false
        session = nil
        continued?.setTaskCompleted(success: success)
        continued = nil
        if background != .invalid { UIApplication.shared.endBackgroundTask(background) }
        background = .invalid
    }
}
