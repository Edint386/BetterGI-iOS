import SwiftUI
import TouchCore

/// A user-initiated, bounded setup session. Independent from game recognition and touches.
@MainActor
final class RecoveryController: ObservableObject {
    enum Phase: Equatable {
        case idle, inspect, importing, publishing, waiting, enteringCode, discovering, connecting, mounting, checking
        var title: String {
            switch self {
            case .idle: ""
            case .inspect: "正在检查本机文件"
            case .importing: "正在校验镜像"
            case .publishing: "正在等待本地网络授权"
            case .waiting: "请到系统设置选择助手"
            case .enteringCode: "请在系统设置中输入配对码"
            case .discovering: "正在查找本机开发者服务"
            case .connecting: "正在验证本机配对和回环"
            case .mounting: "正在向 Apple 验证并挂载镜像"
            case .checking: "正在检查开发者框架"
            }
        }
    }

    @Published private(set) var phase = Phase.idle
    @Published private(set) var saved = false
    @Published private(set) var image: String?
    @Published private(set) var pin: String?
    @Published private(set) var error: RecoveryIssue?
    @Published private(set) var result: String?
    @Published private(set) var tested = false
    private let service = PairingAdvertisement()
    private let audio = SessionAudio()
    private var worker: RecoveryWorker?
    private var resolver: LocalDeveloperService?
    private var operation: Task<Void, Never>?
    private var stopReason: RecoveryIssue?

    var busy: Bool { phase != .idle }
    var canCancel: Bool { worker != nil && phase != .checking }
    var isPairing: Bool { [.publishing, .waiting, .enteringCode].contains(phase) }
    var supported: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        if #available(iOS 27, *) { return true }
        return false
        #endif
    }

    func inspect() async {
        guard !busy else { return }
        phase = .inspect
        defer { phase = .idle }
        do {
            saved = try LocalPairingRecord.exists()
            image = try await Task.detached { try RecoveryStorage.inspect() }.value
        } catch { self.error = (error as? RecoveryIssue) ?? .image }
    }

    func importImage(_ url: URL) {
        guard !busy else { return }
        phase = .importing
        error = nil
        result = nil
        Task {
            defer { phase = .idle }
            do {
                image = try await Task.detached { try RecoveryStorage.importFolder(url) }.value
                result = "镜像已校验并保存在本机。重启后可以复用。"
            } catch { self.error = (error as? RecoveryIssue) ?? .importFailed }
        }
    }

    func forget() {
        guard !busy else { return }
        do {
            try LocalPairingRecord.forget()
            error = nil
            saved = false
            tested = false
            result = "已移除助手保存的配对记录。如需撤销系统信任，请在开发者模式中解除配对。"
        } catch { self.error = .keychain }
    }

    private var unlocked: Bool {
        UIApplication.shared.isProtectedDataAvailable && UIApplication.shared.applicationState == .active
    }

    func begin(_ action: RecoveryWorker.Action, run: RunController) {
        guard !busy, !run.state.running, !run.access.inProgress, !run.keeper.testing else { return }
        result = nil
        error = nil
        stopReason = nil
        guard unlocked else { error = .locked; return }
        guard supported else { error = .unavailable; return }
        guard action == .pair || saved else { error = .record; return }
        guard action != .restore || image != nil else { error = .image; return }
        phase = action == .pair ? .publishing : .discovering
        tested = false
        let job = RecoveryWorker { [weak self] event in self?.receive(event) }
        worker = job
        operation = Task { [weak self] in
            guard let self else { return }
            defer { self.finish() }
            do {
                var port = LocalPairingPorts.standard
                if action == .pair {
                    // Explicit, short-lived audio only so Settings can finish pairing.
                    self.audio.start()
                    self.service.onStatus = { [weak self] success in
                        guard let self else { return }
                        if !success { self.cancel(.bonjour) }
                        else if self.phase == .publishing { self.phase = .waiting }
                    }
                } else {
                    // A Mac may have prepared the device since this screen opened.
                    if action == .restore, await PhoneSession.probe(automation: false) == .frameworksReady {
                        try Task.checkCancellation()
                        self.verify(run)
                        return
                    }
                    try Task.checkCancellation()
                    let finder = LocalDeveloperService()
                    self.resolver = finder
                    port = await finder.resolve()
                    try Task.checkCancellation()
                    guard self.unlocked else { throw RecoveryIssue.locked }
                    self.phase = .connecting
                }
                try await job.execute(action, port: port)
                try Task.checkCancellation()
                switch action {
                case .pair:
                    self.saved = true
                    self.result = "已在本机保存配对。开启本地回环后，可先测试连接。"
                case .test:
                    self.tested = true
                    self.result = "配对和本机回环已验证。测试没有挂载镜像，也没有启动点击。"
                case .restore:
                    self.tested = true
                    self.phase = .checking
                    for _ in 0..<12 {
                        try Task.checkCancellation()
                        if await PhoneSession.probe(automation: false) == .frameworksReady {
                            try Task.checkCancellation()
                            self.verify(run)
                            return
                        }
                        try await Task.sleep(for: .milliseconds(400))
                    }
                    throw RecoveryIssue.frameworks
                }
            } catch {
                self.error = self.stopReason ?? (error as? RecoveryIssue) ?? .internalError
            }
        }
    }

    private func verify(_ run: RunController) {
        guard unlocked else { error = .locked; return }
        run.checkDevice(automation: true)
    }

    private func receive(_ event: RecoveryWorker.Event) {
        guard worker != nil, stopReason == nil else { return }
        switch event {
        case .publish(let info): service.start(info)
        case .pin(let value):
            // Keep the Bonjour entry visible until Settings finishes or the user cancels.
            pin = value
            phase = .enteringCode
        case .authenticated: phase = .connecting
        case .mounting: phase = .mounting
        }
    }

    func cancel(_ reason: RecoveryIssue = .cancelled) {
        guard let worker else { return }
        stopReason = reason
        worker.cancel()
        operation?.cancel()
        resolver?.stop()
        service.stop()
        pin = nil
        audio.stop()
    }

    private func finish() {
        worker?.cancel()
        worker = nil
        operation = nil
        resolver?.stop()
        resolver = nil
        service.stop()
        service.onStatus = nil
        audio.stop()
        pin = nil
        phase = .idle
    }

    func clearFeedback() {
        guard !busy else { return }
        error = nil
        result = nil
    }

    func connectionMayHaveChanged() {
        if tested, !busy {
            tested = false
            result = nil
        }
    }
}
