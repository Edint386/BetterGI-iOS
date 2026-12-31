import BackgroundTasks
import SwiftUI
import TouchCore

@MainActor
final class RunController: ObservableObject {
    @Published var settings: Settings {
        didSet {
            session?.configure(settings)
            if let data = try? JSONEncoder().encode(settings) {
                UserDefaults.standard.set(data, forKey: "touch.preferences.v1")
            }
        }
    }
    @Published private(set) var state = SessionUpdate(status: "等待开始", running: false)
    @Published private(set) var armed = false
    @Published private(set) var recent: [String] = []
    private static let endKey = "device.lastSessionEnd"
    @Published private(set) var lastEnd: SessionEnd?
    let keeper = SessionBackground()
    private let activity = ActivityStatus()
    @Published var showSetup = !UserDefaults.standard.bool(forKey: "deviceGuideSeen")
    @Published private(set) var guideSeen = UserDefaults.standard.bool(forKey: "deviceGuideSeen")
    @Published private(set) var access = AutomationCheck.idle
    @Published private(set) var activityVisible = false
    @Published private(set) var lastVerified = UserDefaults.standard.object(forKey: "automation.lastVerified") as? Date
    private let identifier = (Bundle.main.bundleIdentifier ?? "com.edint.BetterGITouch") + ".session.scan"
    private var session: PhoneSession?
    private let speech = SpeechGate()
    private var soundService: AnyObject?
    private var background = UIBackgroundTaskIdentifier.invalid
    private var continued: BGTask?
    private var registered = false
    private var pending = false
    private var warmed = false
    private var requestID = UUID()
    private var waitingForForeground = false

    init() {
        let saved = UserDefaults.standard.data(forKey: "touch.preferences.v1")
        var initial = saved.flatMap { try? JSONDecoder().decode(Settings.self, from: $0) } ?? Settings()
        initial.resolvePickupDefaults()
        settings = initial
        lastEnd = UserDefaults.standard.string(forKey: Self.endKey).flatMap(SessionEnd.init(rawValue:))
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
                    // 用户决定何时停止，不设置虚假的总帧数。只上报实际完成的读屏帧数。
                    job.progress.totalUnitCount = -1
                    job.progress.cancellationHandler = { [weak self, weak job] in
                        Task { @MainActor in
                            guard let self, let job, self.continued === job else { return }
                            self.stop(.systemStop)
                        }
                    }
                    job.expirationHandler = { [weak self, weak job] in
                        Task { @MainActor [weak job] in
                            guard let self, let job, self.continued === job else { return }
                            self.stop(job.progress.isCancelled ? .systemStop : .expired)
                        }
                    }
                    self.begin()
                }
            }
        }
        #endif
    }

    func dismissSetup() {
        guard !access.inProgress else { return }
        keeper.endTest()
        guideSeen = true
        UserDefaults.standard.set(true, forKey: "deviceGuideSeen")
        showSetup = false
    }

    func checkDevice(automation: Bool) {
        guard !state.running, !access.inProgress, !keeper.testing,
              UIApplication.shared.applicationState == .active else { return }
        access = automation ? .opening : .checkingFrameworks
        Task { [weak self] in
            let waiting = Task { @MainActor [weak self] in
                guard automation else { return }
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
                    if PKInProcess.shared().authorizationWaitSeconds() > 2 {
                        if self?.access == .opening { self?.access = .systemPrompt }
                        return
                    }
                }
            }
            let result = await PhoneSession.probe(automation: automation)
            waiting.cancel()
            self?.recordAccess(result)
        }
    }

    private func recordAccess(_ result: AutomationCheck) {
        access = result
        if result == .verified {
            let now = Date()
            lastVerified = now
            UserDefaults.standard.set(now, forKey: "automation.lastVerified")
        }
    }

    var screenSize: CGSize {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return (windows.first { $0.activationState == .foregroundActive } ?? windows.first)?.screen.nativeBounds.size ?? .zero
    }

    var duoPreset: Bool { settings.usesPreset(.dialogue, for: screenSize) }
    var worldPreset: Bool { settings.usesPreset(.world, for: screenSize) }
    var worldReady: Bool { settings.hasMarker(.world, for: screenSize) }
    var activeSettings: Settings { settings.active(armed: true, screen: screenSize) }

    var canTap: Bool { activeSettings.hasActions }

    var unmarked: [AnchorRole] {
        var required = [AnchorRole]()
        if settings.needsWorld { required.append(.world) }
        if settings.dialogueEnabled {
            required.append(.dialogue)
            if settings.choiceEnabled || settings.tools.hangout { required.append(.choice) }
        }
        return required.filter { !settings.hasMarker($0, for: screenSize) }
    }

    func start(armed: Bool) {
        guard !state.running, !showSetup, !access.inProgress, !keeper.testing, settings.hasActions,
              !armed || canTap else { return }
        self.armed = armed
        // 只保存停止原因枚举。进程被直接结束时没有回调，下次打开仍能解释记录为何中断。
        UserDefaults.standard.set(SessionEnd.interrupted.rawValue, forKey: Self.endKey)
        lastEnd = nil
        recent.removeAll()
        waitingForForeground = false
        requestID = UUID()
        let id = requestID
        if settings.dialogueEnabled && settings.tools.waitForSpeech {
            state = SessionUpdate(status: "请在系统选择器允许共享游戏声音。本轮不使用麦克风。")
            if #available(iOS 27, *) {
                let monitor = GameSpeech(gate:speech)
                soundService = monitor
                monitor.request { [weak self] accepted in
                    guard let self, self.requestID == id, self.state.running else { return }
                    if accepted { self.warmUp(id) }
                    else { self.stop(.preparation,detail:"未取得系统声音。可关闭「等待语音结束」再开始。") }
                }
            } else { stop(.preparation,detail:"本机声音检测需要 iOS 27。请关闭「等待语音结束」。") }
            return
        }
        warmUp(id)
    }

    private func warmUp(_ id: UUID) {
        let current = settings.active(armed: armed, screen: screenSize)
        let needsText = current.needsWorld || current.basics.pageActions || current.scansDailyPanels || current.tools.autoHook
            || (current.dialogueEnabled && (!duoPreset || current.choiceEnabled || current.tools.hangout))
        if needsText && !warmed {
            state = SessionUpdate(status: "正在加载本机文字识别，请先留在助手页面")
            Task { [weak self] in
                do {
                    var ready = true
                    do { try await SampleScene.warmUpTextRecognition() }
                    catch is TextRecognitionFailure { ready = false }
                    guard let self, self.requestID == id, self.state.running else { return }
                    if !ready { self.recent.append("文字识别预热未完成，需要时会在新画面重试。") }
                    self.warmed = ready
                    if UIApplication.shared.applicationState == .active {
                        self.requestTime(id)
                    } else {
                        self.waitingForForeground = true
                        self.state.status = "返回助手后继续申请运行时间"
                    }
                } catch {
                    guard let self, self.requestID == id else { return }
                    self.stop(.preparation, detail: "文字识别加载失败：" + error.localizedDescription)
                }
            }
        } else {
            requestTime(id)
        }
    }

    private func requestTime(_ id: UUID) {
        guard id == requestID else { return }
        guard UIApplication.shared.applicationState == .active else {
            waitingForForeground = true
            state = SessionUpdate(status: "回到助手后继续申请运行时间")
            return
        }
        state = SessionUpdate(status: "正在申请本轮运行时间")
        if keeper.start() {
            activityVisible = activity.begin(id: id, armed: armed) { [weak self] in
                guard let self, self.requestID == id else { return }
                self.stop(.activityStop)
            }
            begin()
            return
        }
        #if !targetEnvironment(simulator)
        if #available(iOS 26, *), registered {
            let request = BGContinuedProcessingTaskRequest(identifier: identifier,
                                                          title: "BetterGI for iOS", subtitle: armed ? "游戏内识别与点击" : "仅观察游戏画面")
            request.strategy = .fail
            pending = true
            do {
                try BGTaskScheduler.shared.submit(request)
                Task { [weak self] in
                    try? await Task.sleep(for: .seconds(5))
                    if let self, self.requestID == id, self.pending { self.state.status = "等待 iOS 分配后台执行时间" }
                }
            } catch {
                pending = false
                stop(.denied)
            }
            return
        }
        #endif
        background = UIApplication.shared.beginBackgroundTask(withName: "游戏短时观察") { [weak self] in
            Task { @MainActor in
                guard let self, self.requestID == id else { return }
                self.stop(.expired)
            }
        }
        guard background != .invalid else {
            stop(.denied)
            return
        }
        begin()
    }

    private func begin() {
        let worker = PhoneSession()
        session = worker
        worker.start(settings: settings, armed: armed, assistantVisible: UIApplication.shared.applicationState != .background,
                     speech: speech) { [weak self, weak worker] update in
            Task { @MainActor in
                guard let self, let worker, self.session === worker else { return }
                self.receive(update)
            }
        }
    }

    private func receive(_ update: SessionUpdate) {
        state = update
        if let access = update.access, access != self.access { recordAccess(access) }
        if update.running { activity.receive(update) }
        if recent.first != update.status { recent.insert(update.status, at: 0) }
        if recent.count > 12 { recent.removeLast() }
        if #available(iOS 26, *), let job = continued as? BGContinuedProcessingTask {
            job.progress.completedUnitCount = Int64(update.frames)
            let subtitle = update.paused ? "已暂停 · 返回游戏后继续" : (armed ? "游戏内识别与点击" : "仅观察游戏画面")
            if job.subtitle != subtitle { job.updateTitle("BetterGI for iOS", subtitle: subtitle) }
        }
        if !update.running {
            finish(update.failure ?? .unreadable)
            if update.access == .failed("developer_framework_unavailable"),
               UIApplication.shared.applicationState == .active {
                showSetup = true
            }
        }
    }

    func sceneChanged(_ phase: ScenePhase) {
        session?.setAssistantVisible(phase != .background)
        if phase != .background { speech.disarm() }
        if phase == .background { keeper.enteredBackground() }
        if phase == .active { keeper.refresh() }
        if phase == .active && state.running && waitingForForeground {
            waitingForForeground = false
            requestTime(requestID)
        }
    }

    func stop(_ reason: SessionEnd = .manual, detail: String? = nil) {
        guard state.running || pending || session != nil else { return }
        waitingForForeground = false
        requestID = UUID()
        session?.cancel()
        if pending { BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: identifier) }
        state.status = detail ?? reason.message
        state.running = false
        state.paused = false
        finish(reason)
    }

    private func finish(_ end: SessionEnd) {
        if #available(iOS 27, *) { (soundService as? GameSpeech)?.stop() }
        soundService = nil
        speech.disarm()
        lastEnd = end
        UserDefaults.standard.set(end.rawValue, forKey: Self.endKey)
        keeper.stop()
        activity.finish()
        activityVisible = false
        pending = false
        session = nil
        continued?.setTaskCompleted(success: end.completed)
        continued = nil
        if background != .invalid { UIApplication.shared.endBackgroundTask(background) }
        background = .invalid
    }
}
