import Foundation
import CoreGraphics
import TouchCore

struct SessionUpdate: Sendable {
    var status: String
    var frames = 0
    var proposed = 0
    var sent = 0
    var elapsed = 0
    var diagnostics = ""
    var readTime = 0.0
    var analysisTime = 0.0
    var touchTime = 0.0
    var expiredFrames = 0
    var displayPauses = 0
    var lastDisplayIssue = ""

    var timings: String {
        guard frames > 0 else { return "" }
        let capture = Int(1000 * readTime / Double(frames))
        let recognition = Int(1000 * analysisTime / Double(frames))
        let delivery = sent > 0 ? " · 触摸 \(Int(1000 * touchTime / Double(sent))) ms" : ""
        return "平均读屏 \(capture) ms · 识别 \(recognition) ms" + delivery + " · 过期 \(expiredFrames) 帧"
    }
    var running = true
}

struct PhoneFailure: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// Poki 原生接口是阻塞调用。在同一条工作队列内顺序读屏、识别和点击，不积压动作。
final class PhoneSession: @unchecked Sendable {
    private static let queue = DispatchQueue(label: "com.edint.BetterGITouch.phone", qos: .userInitiated)
    private let lock = NSLock()
    private var stopped = false
    private var cancelled: Bool { lock.withLock { stopped } }
    private var now: Double { ProcessInfo.processInfo.systemUptime }

    func cancel() { lock.withLock { stopped = true } }

    func start(settings: Settings, armed: Bool, seconds: Int, update: @escaping @Sendable (SessionUpdate) -> Void) {
        Self.queue.async {
            let device = PKInProcess.shared()
            var state = SessionUpdate(status: "正在检查开发者框架")
            update(state)
            defer {
                _ = device.close()
                state.running = false
                if self.cancelled { state.status = "已停止" }
                update(state)
            }
            do {
                guard !self.cancelled else { return }
                guard device.developerFrameworksAvailable() else {
                    throw PhoneFailure("开发者框架不可用。请连接 Xcode 并在设备上启用开发者模式，等待设备准备完成。")
                }
                guard !device.screenLocked() else { throw PhoneFailure("设备已锁定，已停止") }
                state.status = "请按系统提示允许 UI 自动化"
                update(state)
                let ready = device.prepare()
                guard ready["ok"] as? Bool == true else {
                    let code = ready["code"] as? String ?? "unknown"
                    throw PhoneFailure("自动化会话未建立（\(code)）。请检查系统权限。")
                }
                guard !self.cancelled else { return }
                var policy = SessionPolicy(settings: settings, armed: armed)
                let target = settings.region.rawValue
                // 同像素静态帧允许复用 OCR。触摸或画面变化后立即失效。
                var previousData: Data?
                var previousAnalysis: Analysis?
                var previousSpace: TouchSpace?
                var previousGeneration: UInt64?
                var previousOrientation: Int?
                var previousAfterClaim = false
                var recovery = DisplayRecovery()

                func clearCache() {
                    previousData = nil
                    previousAnalysis = nil
                    previousSpace = nil
                    previousGeneration = nil
                    previousOrientation = nil
                }

                func hold(_ status: DisplayRecovery.Status) throws {
                    switch status {
                    case .ready: return
                    case .stop(let reason): throw PhoneFailure(reason)
                    case .waiting(let message):
                        clearCache()
                        policy.invalidateFrames()
                        state.status = message
                        state.displayPauses = recovery.interruptions
                        state.lastDisplayIssue = recovery.lastReason
                        update(state)
                    }
                }
                let start = self.now
                var entered = false
                var foregroundAt: Double?
                state.status = "请在 15 秒内切换到原神横屏界面"
                update(state)
                while !self.cancelled && self.now - start < Double(seconds) {
                    let loopStart = self.now
                    if let status = recovery.expired(at: loopStart) { try hold(status) }
                    guard !device.screenLocked() else { throw PhoneFailure("设备已锁定，已停止") }
                    let currentBundle = device.frontBundleID()
                    guard currentBundle == target else {
                        if currentBundle == nil && recovery.isWaiting {
                            Thread.sleep(forTimeInterval: 0.15)
                            continue
                        }
                        if entered { throw PhoneFailure("已离开游戏，自动停止") }
                        foregroundAt = nil
                        if self.now - start > 15 { throw PhoneFailure("等待切换到游戏超时") }
                        Thread.sleep(forTimeInterval: 0.32)
                        continue
                    }
                    guard !self.cancelled else { return }
                    if !entered {
                        // 首次跨应用切换时前台 PID 可能先于旋转过渡和窗口绝对坐标更新。
                        if foregroundAt == nil {
                            foregroundAt = self.now
                            state.status = "正在确认全屏横向布局"
                            update(state)
                        }
                        let visibleFor = self.now - (foregroundAt ?? self.now)
                        guard visibleFor < 12 else { throw PhoneFailure("未确认全屏横向布局，已停止") }
                        if visibleFor < 0.35 {
                            Thread.sleep(forTimeInterval: 0.08)
                            continue
                        }
                    }
                    var cadence = 0.16
                    try autoreleasepool {
                        #if targetEnvironment(simulator)
                        // 仅在独立 QA 客户端注入一次丢帧，验证已累积的确认帧不会跨错误复用。
                        if settings.region == .fixture && state.frames == 1 && recovery.interruptions == 0 &&
                            ProcessInfo.processInfo.environment["TOUCH_BASIC_QA"] == "1" {
                            state.diagnostics = "QA 模拟 display_changed_during_screenshot"
                            try hold(recovery.interrupt("display_changed_during_screenshot", now: self.now))
                            return
                        }
                        #endif
                        let generation = device.generation()
                        let panel = device.displayGeometry()
                        // Duo 的全屏读帧在 Poki 内部已前后核验面板及方向。
                        // 仅复用上一次确认的全屏范围，首次、点按后和布局变化后重新查询窗口树。
                        let knownPanel = entered && panel.routesDisplay.boolValue && panel.peer.isNull
                            && device.viewport.isNull && previousSpace?.points == panel.bounds.size
                            && previousSpace?.revision == panel.orientationRevision
                            && previousOrientation == panel.orientation && previousGeneration == generation
                        let capturedAt = self.now
                        var error: NSString?
                        guard let data = device.screenshot(&error, refreshViewport: !knownPanel) else {
                            try hold(recovery.interrupt(error as String? ?? "unknown", now: self.now))
                            return
                        }
                        let received = self.now
                        let geometry = device.displayGeometry()
                        guard geometry.peer.isNull, device.viewport.isNull,
                              geometry.bounds.width > geometry.bounds.height,
                              geometry.orientation == 3 || geometry.orientation == 4 else {
                            try hold(recovery.interrupt("landscape_required", now: self.now))
                            return
                        }
                        guard !self.cancelled else { return }
                        let capture = try Detector.Capture(data)
                        let pixels = capture.pixels
                        let space: TouchSpace
                        do {
                            space = try Self.space(device, geometry, pixels)
                        } catch TouchError.invalidGeometry {
                            try hold(recovery.interrupt("screenshot_does_not_match_active_display", now: self.now))
                            return
                        } catch TouchError.portrait {
                            try hold(recovery.interrupt("landscape_required", now: self.now))
                            return
                        }
                        let stamp = FrameStamp(target: target, space: space, generation: generation, capturedAt: capturedAt)
                        let status = recovery.accept(stamp, orientation: geometry.orientation, now: self.now)
                        guard status == .ready else {
                            state.diagnostics = ""
                            try hold(status)
                            return
                        }
                        let result: Analysis
                        let afterClaim = policy.awaitingReward(at: received)
                        let repeated = previousAfterClaim == afterClaim && previousGeneration == generation
                            && previousOrientation == geometry.orientation && previousSpace == space && previousData == data
                        if repeated, let previousAnalysis {
                            result = previousAnalysis
                        } else {
                            result = try Detector.analyzeScreen(capture, settings: settings, afterClaim: afterClaim).analysis
                        }
                        let analyzed = self.now
                        entered = true
                        previousSpace = space
                        previousAnalysis = result
                        previousData = data
                        previousGeneration = generation
                        previousOrientation = geometry.orientation
                        previousAfterClaim = afterClaim
                        let front = device.frontBundleID()
                        guard front == target, !self.cancelled else {
                            throw PhoneFailure("前台应用变化，已停止")
                        }
                        let checked = self.now
                        state.readTime += (received - loopStart) + (checked - analyzed)
                        state.analysisTime += analyzed - received
                        if checked - capturedAt > Layout.standard.maxAge { state.expiredFrames += 1 }
                        cadence = result.observation.hasDialogueAnchor || result.observation.hasIntertitle ? 0.08 : 0.16
                        #if targetEnvironment(simulator)
                        state.diagnostics = "[\(Int(pixels.width))×\(Int(pixels.height)), 截图 \(Int((received-capturedAt)*1000))ms, 识别 \(Int((analyzed-received)*1000))ms, 复用 \(repeated), \(result.reason)]"
                        if settings.region == .fixture && settings.basics.chests {
                            let labels = result.observation.items + result.observation.pageLabels + result.observation.controls
                            state.diagnostics += " " + labels.map { "\($0.text)(\(Int($0.confidence * 100)))" }.joined(separator: ",")
                        }
                        #endif
                        state.frames += 1
                        state.elapsed = Int(checked - start)
                        switch policy.consider(result, stamp: stamp, now: checked) {
                        case .waiting(let why):
                            state.status = why
                        case .preview(let action):
                            state.proposed += 1
                            state.status = "只观察 · \(action.kind.title)"
                        case .tap(let action):
                            guard armed else { throw PhoneFailure("未启用点击") }
                            let current = device.displayGeometry()
                            let freshSpace = try Self.space(device, current, pixels)
                            let locked = device.screenLocked()
                            guard current.orientation == geometry.orientation,
                                  current.toFixed == geometry.toFixed,
                                  stamp.stillValid(bundle: front, current: freshSpace,
                                                   generation: device.generation(), now: self.now, locked: locked),
                                  !self.cancelled, self.now - start < Double(seconds) else {
                                throw PhoneFailure("画面或触屏状态发生变化，本次操作已取消")
                            }
                            let point = try space.touch(action.point)
                            let finger = [PKTouchPoint.at(point, offset: 0), PKTouchPoint.at(point, offset: 0.05)]
                            let dispatchStart = self.now
                            let outcome = device.touch([finger], timeout: 2, geometry: geometry)
                            guard outcome.delivery == .sent else {
                                // 回包丢失时不重发，避免双击。
                                throw PhoneFailure("无法确认触摸派发，已停止（\(outcome.code ?? "unknown")）")
                            }
                            state.proposed += 1
                            clearCache()
                            policy.delivered(action, at: self.now)
                            state.touchTime += self.now - dispatchStart
                            state.sent += 1
                            state.status = "已发送 · \(action.kind.title)"
                        }
                        update(state)
                    }
                    // 一轮读屏本身已经较慢时，不再在它之后固定睡 200 ms。
                    let remaining = cadence - (self.now - loopStart)
                    if remaining > 0 { Thread.sleep(forTimeInterval: remaining) }
                }
                state.status = entered ? "本轮已结束" : "未确认可用的游戏画面"
            } catch {
                state.status = error.localizedDescription
            }
        }
    }

    private static func space(_ device: PKInProcess, _ display: PKDisplayGeometry, _ pixels: CGSize) throws -> TouchSpace {
        // 第一版只接收独占的全屏横屏，不猜测分屏/悬浮窗坐标。
        guard display.peer.isNull, device.viewport.isNull,
              display.orientation == 3 || display.orientation == 4 else { throw TouchError.invalidGeometry }
        return try TouchSpace(pixels: pixels, points: display.bounds.size, revision: display.orientationRevision)
    }
}
