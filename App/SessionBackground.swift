// Based on Poki's session-scoped background strategy. See Vendor/Poki/NOTICE.md.
import ActivityKit
import BackgroundTasks
import CoreLocation
import TouchCore
import UIKit

/// 只在持续运行模式下、用户手动开始本轮任务后持有资源。退出进程不恢复自动点击。
@MainActor
final class SessionBackground: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let modeKey = "device.background.mode"
    private static let locationKey = "device.background.location"
    private static let askedKey = "device.background.askedAlways"
    private let audio = SessionAudio()
    private let location = CLLocationManager()
    private let defaults = UserDefaults.standard
    private var checkLoop: Task<Void, Never>?
    private var testTask: Task<Void, Never>?
    private var lastAttempt: TimeInterval = -.infinity
    private var refreshID: String?
    @Published private var locationFailed = false

    @Published private(set) var mode: BackgroundMode
    @Published private(set) var locationOptIn: Bool
    @Published private(set) var askedAlways: Bool
    @Published private(set) var authorization: CLAuthorizationStatus
    @Published private(set) var refreshStatus = UIApplication.shared.backgroundRefreshStatus
    @Published private(set) var refreshScheduled = false
    @Published private(set) var activitiesEnabled = ActivityAuthorizationInfo().areActivitiesEnabled
    @Published private(set) var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @Published private(set) var active = false
    @Published private(set) var audioPlaying = false
    @Published private(set) var locationRunning = false
    @Published private(set) var testing = false
    @Published private(set) var testPassed: Bool?
    @Published private(set) var fallbackReason: String?

    override init() {
        mode = BackgroundMode.selected(defaults.string(forKey: Self.modeKey))
        locationOptIn = defaults.bool(forKey: Self.locationKey)
        askedAlways = defaults.bool(forKey: Self.askedKey)
        authorization = location.authorizationStatus
        super.init()
        location.delegate = self
        location.desiredAccuracy = kCLLocationAccuracyHundredMeters
        location.distanceFilter = kCLDistanceFilterNone
        location.pausesLocationUpdatesAutomatically = false
        audio.changed = { [weak self] in self?.updateAudio() }
        registerRefresh()
    }

    var summary: String {
        if testing { return "正在测试静音音频" }
        if locationRunning { return "音频中断 · 定位辅助中" }
        if active { return audioPlaying ? "持续运行 · 静音混音" : "音频暂不可用 · 等待恢复" }
        return fallbackReason ?? mode.title
    }

    var locationDescription: String {
        if !locationOptIn { return "未启用" }
        if locationFailed { return "定位服务暂不可用" }
        switch authorization {
        case .authorizedAlways: return locationRunning ? "辅助中" : "已允许 · 待命"
        case .authorizedWhenInUse: return "仅使用期间，尚未生效"
        case .denied: return "已拒绝"
        case .restricted: return "受系统限制"
        default: return "等待授权"
        }
    }

    func select(_ value: BackgroundMode) {
        guard !active, !testing else { return }
        mode = value
        fallbackReason = nil
        defaults.set(value.rawValue, forKey: Self.modeKey)
    }

    func optIntoLocation(_ enabled: Bool) {
        guard !active else { return }
        locationOptIn = enabled
        defaults.set(enabled, forKey: Self.locationKey)
        if !enabled { setLocation(false) }
    }

    /// 只由前台引导页的按钮调用。不会在运行、回到前台或刷新时弹定位授权。
    func askLocation() {
        guard !active, locationOptIn, mode == .mixedAudio,
              UIApplication.shared.applicationState == .active else { return }
        switch location.authorizationStatus {
        case .notDetermined: location.requestWhenInUseAuthorization()
        case .authorizedWhenInUse where !askedAlways:
            askedAlways = true
            defaults.set(true, forKey: Self.askedKey)
            location.requestAlwaysAuthorization()
        default: break
        }
    }

    func refresh() {
        authorization = location.authorizationStatus
        activitiesEnabled = ActivityAuthorizationInfo().areActivitiesEnabled
        refreshStatus = UIApplication.shared.backgroundRefreshStatus
        lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        if active { maintain() }
        if !plan.scheduleRefresh { cancelRefresh() }
    }

    private var plan: BackgroundPlan {
        BackgroundPlan(active: active, audioPlaying: audio.playing, locationOptIn: locationOptIn,
                       alwaysGranted: authorization == .authorizedAlways,
                       refreshAvailable: refreshStatus == .available)
    }

    /// 引导页的测试不启动任务、不请求后台时间或定位。
    func testAudio() {
        guard !active, !testing, UIApplication.shared.applicationState == .active else { return }
        testing = true
        testPassed = nil
        audio.start()
        testTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
            guard let self, self.testing else { return }
            self.testPassed = self.audio.playing
            self.endTest()
        }
    }

    func endTest() {
        guard testing else { return }
        testTask?.cancel()
        testTask = nil
        audio.stop()
        testing = false
    }

    /// 返回 false 时继续使用现有系统任务。失败不会在后台自行请求权限。
    func start() -> Bool {
        endTest()
        fallbackReason = nil
        guard mode == .mixedAudio, UIApplication.shared.applicationState == .active else { return false }
        refresh()
        active = true
        locationFailed = false
        lastAttempt = ProcessInfo.processInfo.systemUptime
        audio.start()
        updateAudio()
        guard audioPlaying || locationRunning else {
            stop()
            fallbackReason = "静音音频未启动 · 已切换系统管理"
            return false
        }
        checkLoop = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
                guard let self, self.active else { return }
                self.maintain()
            }
        }
        scheduleRefresh()
        return true
    }

    func stop() {
        active = false
        fallbackReason = nil
        checkLoop?.cancel()
        checkLoop = nil
        endTest()
        audio.stop()
        audioPlaying = false
        setLocation(false)
        cancelRefresh()
    }

    func enteredBackground() {
        endTest()
        if active { scheduleRefresh() }
    }

    private func updateAudio() {
        guard active else { return }
        if audioPlaying != audio.playing { audioPlaying = audio.playing }
        setLocation(plan.needLocation && !locationFailed)
    }

    private func maintain() {
        guard active else { return }
        updateAudio()
        let now = ProcessInfo.processInfo.systemUptime
        if plan.retryAudio(after: now - lastAttempt, interrupted: audio.interrupted) {
            lastAttempt = now
            audio.restart()
        }
    }

    private func setLocation(_ enabled: Bool) {
        guard enabled != locationRunning else { return }
        if enabled {
            location.allowsBackgroundLocationUpdates = true
            location.showsBackgroundLocationIndicator = true
            location.startUpdatingLocation()
        } else {
            location.stopUpdatingLocation()
            location.allowsBackgroundLocationUpdates = false
        }
        locationRunning = enabled
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.authorization = self.location.authorizationStatus
            self.locationFailed = false
            self.updateAudio()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // 不检查坐标、保存位置或向网络发送数据。
        Task { @MainActor [weak self] in self?.maintain() }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard (error as? CLError)?.code != .locationUnknown else { return }
        Task { @MainActor [weak self] in
            guard let self, self.locationRunning else { return }
            self.locationFailed = true
            self.setLocation(false)
        }
    }

    private func registerRefresh() {
        #if !targetEnvironment(simulator)
        let ids = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String]
        guard let id = ids?.first(where: { $0.hasSuffix(".refresh") }) else { return }
        let ok = BGTaskScheduler.shared.register(forTaskWithIdentifier: id, using: .main) { [weak self] job in
            let wake = Task { @MainActor in
                defer { job.setTaskCompleted(success: !Task.isCancelled) }
                guard !Task.isCancelled, let self, self.active else { return }
                self.maintain()
                self.scheduleRefresh()
            }
            job.expirationHandler = { wake.cancel() }
        }
        if ok { refreshID = id }
        #endif
    }

    private func scheduleRefresh() {
        guard plan.scheduleRefresh, let refreshID else { return }
        let request = BGAppRefreshTaskRequest(identifier: refreshID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
            refreshScheduled = true
        } catch {
            refreshScheduled = false
        }
    }

    private func cancelRefresh() {
        if let refreshID { BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: refreshID) }
        refreshScheduled = false
    }
}
