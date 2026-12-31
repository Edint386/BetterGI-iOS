import Foundation
import UIKit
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
    var unreadableFrames = 0
    var responses = ResponseHistory()
    var skillEnd: Date?
    var burstEnd: Date?
    var displayPauses = 0
    var lastDisplayIssue = ""

    var timings: String {
        guard frames > 0 else { return "" }
        let capture = Int(1000 * readTime / Double(frames))
        let recognition = Int(1000 * analysisTime / Double(frames))
        let delivery = sent > 0 ? " · 触摸 \(Int(1000 * touchTime / Double(sent))) ms" : ""
        let errors = unreadableFrames == 0 ? "" : " · 识别中断 \(unreadableFrames) 帧"
        let last = responses.entries.first.map {
            "\n最近\($0.deliveryMS == nil ? "建议" : "操作") · \($0.kind.title) \($0.totalMS) ms"
        } ?? ""
        return "平均读屏 \(capture) ms · 识别 \(recognition) ms" + delivery + " · 过期 \(expiredFrames) 帧" + errors + last
    }
    var access: AutomationCheck?
    var failure: SessionEnd?
    var paused = false
    var running = true
}

struct PhoneFailure: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// Poki 原生接口是阻塞调用。在同一条工作队列内顺序读屏、识别和点击，不积压动作。
final class PhoneSession: @unchecked Sendable {
    private static let lastFoodKey = "device.lastFoodUse"
    private static let queue = DispatchQueue(label: "com.edint.BetterGITouch.phone", qos: .userInitiated)
    private let lock = NSCondition()
    private var stopped = false
    // 主线程只发布配置和可见性。任何一次变化都会让正在识别的旧帧失效。
    private struct Input {
        var settings = Settings()
        var assistantVisible = false
        var revision: UInt64 = 0
    }
    private var input = Input()
    private var snapshot: Input { lock.withLock { input } }

    func configure(_ settings: Settings) {
        lock.withLock {
            input.settings = settings
            input.revision &+= 1
            lock.signal()
        }
    }

    func setAssistantVisible(_ visible: Bool) {
        lock.withLock {
            guard input.assistantVisible != visible else { return }
            input.assistantVisible = visible
            input.revision &+= 1
            lock.signal()
        }
    }

    private func valid(_ revision: UInt64) -> Bool {
        lock.withLock { !stopped && !input.assistantVisible && input.revision == revision }
    }
    private var cancelled: Bool { lock.withLock { stopped } }
    private var now: Double { ProcessInfo.processInfo.systemUptime }

    func cancel() {
        lock.withLock {
            stopped = true
            lock.signal()
        }
    }

    // One serial worker waits here. Stop, settings and scene changes wake it immediately,
    // including a change that raced the transition from a native call to this wait.
    private func waitForNextFrame(_ seconds: Double, revision: UInt64) {
        guard seconds > 0 else { return }
        lock.withLock {
            guard !stopped, input.revision == revision else { return }
            _ = lock.wait(until: Date(timeIntervalSinceNow: seconds))
        }
    }

    /// 与正式运行共用队列和系统授权路径。引导验证不创建识别循环，也不发送任何触摸。
    static func probe(automation: Bool) async -> AutomationCheck {
        await withCheckedContinuation { callback in
            queue.async {
                let device = PKInProcess.shared()
                guard device.developerFrameworksAvailable() else {
                    callback.resume(returning: .failed("developer_framework_unavailable"))
                    return
                }
                guard automation else {
                    callback.resume(returning: .frameworksReady)
                    return
                }
                let result = prepare(device)
                _ = device.close()
                callback.resume(returning: result)
            }
        }
    }

    private static func prepare(_ device: PKInProcess) -> AutomationCheck {
        guard !device.screenLocked() else { return .failed("screen_locked") }
        // iOS 首次授权可能弹密码界面，不能由后台唤醒发起。
        guard DispatchQueue.main.sync(execute: { UIApplication.shared.applicationState == .active }) else {
            return .failed("foreground_required")
        }
        let result = device.prepare()
        if result["ok"] as? Bool == true { return .verified }
        return .failed(result["code"] as? String ?? "unknown")
    }

    func start(settings initial: Settings, armed: Bool, assistantVisible: Bool = false,
               speech: SpeechGate = SpeechGate(),
               update: @escaping @Sendable (SessionUpdate) -> Void) {
        lock.withLock {
            input.settings = initial
            input.assistantVisible = assistantVisible
        }
        Self.queue.async {
            let device = PKInProcess.shared()
            var state = SessionUpdate(status: "正在检查开发者框架")
            update(state)
            defer {
                speech.disarm()
                _ = device.close()
                state.running = false
                if self.cancelled { state.status = "已停止" }
                update(state)
            }
            do {
                guard !self.cancelled else { return }
                guard device.developerFrameworksAvailable() else {
                    state.access = .failed("developer_framework_unavailable")
                    throw PhoneFailure("本次开机的开发者服务还没准备好。打开「手机恢复」或用 Xcode 准备后重试。")
                }
                state.status = "请按系统提示允许 UI 自动化"
                update(state)
                guard !self.cancelled else { return }
                let access = Self.prepare(device)
                state.access = access
                guard access == .verified else {
                    state.failure = .preparation
                    throw PhoneFailure(access.guidance)
                }
                guard !self.cancelled else { return }
                var lastFoodTime = -Double.infinity
                #if !targetEnvironment(simulator)
                if let date = UserDefaults.standard.object(forKey:Self.lastFoodKey) as? Date {
                    lastFoodTime = self.now - max(0,Date().timeIntervalSince(date))
                }
                #endif
                var policy = SessionPolicy(settings: initial, armed: armed, lastFoodTime:lastFoodTime)
                var revision: UInt64 = 0
                var policySize: CGSize?
                var entered = false
                var foregroundAt: Double?
                // 同像素静态帧允许复用 OCR。触摸或画面变化后立即失效。
                var previousData: Data?
                var previousAnalysis: Analysis?
                var previousSpace: TouchSpace?
                var previousGeneration: UInt64?
                var previousOrientation: Int?
                var previousAfterClaim = false
                var previousContext: ScanContext?
                var recovery = DisplayRecovery()
                #if targetEnvironment(simulator)
                // The setup transition itself may have registered display interruptions.
                var simulateDisplayChange = initial.region == .fixture &&
                    ProcessInfo.processInfo.environment["TOUCH_BASIC_QA"] == "1"
                #endif
                var cooldowns = SkillClock()

                func resetSignals() {
                    speech.disarm()
                    cooldowns.clear()
                    state.skillEnd = nil
                    state.burstEnd = nil
                }

                func clearCache() {
                    previousData = nil
                    previousAnalysis = nil
                    previousSpace = nil
                    previousGeneration = nil
                    previousOrientation = nil
                    previousContext = nil
                }

                func hold(_ status: DisplayRecovery.Status) throws {
                    switch status {
                    case .ready: return
                    case .stop(let reason): throw PhoneFailure(reason)
                    case .waiting(let message):
                        resetSignals()
                        clearCache()
                        policy.invalidateFrames()
                        if state.paused && state.status == message && state.displayPauses == recovery.interruptions { return }
                        state.paused = true
                        state.status = message
                        state.diagnostics = ""
                        state.displayPauses = recovery.interruptions
                        state.lastDisplayIssue = recovery.lastReason
                        update(state)
                    }
                }
                let start = self.now
                func pause(_ reason: String) {
                    resetSignals()
                    if foregroundAt != nil || entered {
                        _ = recovery.interrupt("target_interrupted", now: self.now)
                        policy.invalidateFrames()
                        clearCache()
                        entered = false
                        foregroundAt = nil
                    }
                    if !state.paused || state.status != reason {
                        state.status = reason
                        state.paused = true
                        state.diagnostics = ""
                        update(state)
                    }
                }

                let waitForGame = "请切换到原神横屏界面，返回游戏后自动继续"
                pause(waitForGame)
                while !self.cancelled {
                    let loopStart = self.now
                    let input = self.snapshot
                    let target = input.settings.region.rawValue
                    if revision != input.revision {
                        revision = input.revision
                        policySize = nil
                        policy.apply(input.settings)
                        pause("设置或前台已变化，等待返回游戏")
                    }
                    if input.assistantVisible || !input.settings.hasActions {
                        pause(input.settings.hasActions ? waitForGame : "已暂停，等待开启功能")
                        self.waitForNextFrame(0.25, revision: revision)
                        continue
                    }
                    if device.screenLocked() {
                        pause("锁屏期间已暂停，解锁并返回游戏后继续")
                        self.waitForNextFrame(0.75, revision: revision)
                        continue
                    }
                    // 暂停期间只查询前台。运行时由原生截图前、后的同一轮窗口检查核实目标。
                    guard ((entered && !recovery.isWaiting) || device.frontBundleID() == target),
                          self.valid(revision) else {
                        pause("游戏不在前台，已暂停读屏和点击")
                        self.waitForNextFrame(0.20, revision: revision)
                        continue
                    }
                    // 切换应用和旋转时，前台 PID 可能先于窗口和触摸坐标稳定。
                    if foregroundAt == nil {
                        foregroundAt = self.now
                        state.status = "正在确认全屏横向布局"
                        state.paused = true
                        update(state)
                    }
                    if let foregroundAt, self.now - foregroundAt < 0.12 {
                        self.waitForNextFrame(foregroundAt + 0.12 - self.now, revision: revision)
                        continue
                    }
                    var cadence = 0.10
                    try autoreleasepool {
                        #if targetEnvironment(simulator)
                        // 仅在独立 QA 客户端注入一次丢帧，验证已累积的确认帧不会跨错误复用。
                        if simulateDisplayChange && state.frames == 1 {
                            simulateDisplayChange = false
                            let code = "display_changed_during_screenshot"
                            let result = recovery.interrupt(code, now: self.now)
                            if case .waiting(let message) = result {
                                try hold(.waiting("QA 模拟 \(code) · \(message)"))
                            } else {
                                try hold(result)
                            }
                            return
                        }
                        #endif
                        let generation = device.generation()
                        guard self.valid(revision) else { return }
                        var capturedAt = self.now
                        var error: NSString?
                        guard let data = device.gameScreenshot(for: target, capturedAt: &capturedAt, code: &error) else {
                            guard error as String? != "target_interrupted", self.valid(revision),
                                  !device.screenLocked(), device.frontBundleID() == target else {
                                pause("游戏不在前台，已暂停读屏和点击")
                                cadence = 0.20
                                return
                            }
                            try hold(recovery.interrupt(error as String? ?? "unknown", now: self.now))
                            cadence = 0.22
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
                        guard self.valid(revision) else { return }
                        guard let capture = try? Detector.Capture(data) else {
                            try hold(recovery.interrupt("no_picture", now: self.now))
                            return
                        }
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
                        // 以当前游戏截图的画幅为准。切换面板后不会沿用另一块屏幕的手动标记。
                        let settings = input.settings.active(armed: armed, screen: pixels)
                        if policySize != pixels {
                            policy.apply(settings)
                            policySize = pixels
                            clearCache()
                        }
                        guard settings.hasActions else {
                            pause("当前画幅缺少标记，回助手标定后可继续")
                            cadence = 0.8
                            return
                        }
                        let result: Analysis
                        let afterClaim = policy.awaitingReward(at: received)
                        let context = policy.context(at: received)
                        let repeated = previousContext == context && previousAfterClaim == afterClaim && previousGeneration == generation
                            && previousOrientation == geometry.orientation && previousSpace == space && previousData == data
                        do {
                            #if targetEnvironment(simulator)
                            if settings.region == .fixture && state.frames == 1 && state.unreadableFrames == 0 &&
                                ProcessInfo.processInfo.environment["TOUCH_GUILD_QA"] == "1" {
                                throw TextRecognitionFailure(code: 13)
                            }
                            #endif
                            if repeated, let previousAnalysis {
                                result = previousAnalysis
                            } else {
                                result = try Detector.analyzeScreen(capture, settings: settings, afterClaim: afterClaim, context:context).analysis
                            }
                        } catch let failure as TextRecognitionFailure {
                            // 保留任务，丢弃出错前的候选，并从下一张新截图重新识别。
                            clearCache()
                            policy.invalidateFrames()
                            state.unreadableFrames += 1
                            state.status = "本帧文字识别中断，等待新画面（Vision \(failure.code)）"
                            state.paused = true
                            state.diagnostics = ""
                            cadence = 0.35
                            update(state)
                            return
                        } catch TouchError.invalidImage {
                            try hold(recovery.interrupt("no_picture", now: self.now))
                            return
                        }
                        let analyzed = self.now
                        entered = true
                        previousSpace = space
                        previousAnalysis = result
                        previousData = data
                        previousGeneration = generation
                        previousOrientation = geometry.orientation
                        previousAfterClaim = afterClaim
                        previousContext = context
                        guard self.valid(revision), !device.screenLocked(), device.generation() == generation else {
                            pause("前台已变化，等返回游戏后继续")
                            return
                        }
                        state.paused = false
                        let checked = self.now
                        if settings.tools.waitForSpeech && result.observation.hasDialogueAnchor &&
                            checked - capturedAt <= Layout.standard.maxAge {
                            speech.arm(at:checked)
                        } else { speech.disarm() }
                        if !settings.tools.cooldowns || !result.observation.hasWorldAnchor {
                            cooldowns.clear()
                        } else if let reading = result.observation.skillReading, checked - capturedAt <= Layout.standard.maxAge {
                            cooldowns.read(reading,at:capturedAt)
                        }
                        func endDate(_ end:Double?, _ previous:Date?) -> Date? {
                            guard let end, end > checked else { return nil }
                            let date = Date().addingTimeInterval(end-checked)
                            if let previous, abs(previous.timeIntervalSince(date)) < 0.65 { return previous }
                            return date
                        }
                        state.skillEnd = endDate(cooldowns.skillEnd,state.skillEnd)
                        state.burstEnd = endDate(cooldowns.burstEnd,state.burstEnd)
                        state.readTime += (received - loopStart) + (checked - analyzed)
                        state.analysisTime += analyzed - received
                        if repeated { state.responses.reusedFrame() }
                        let usableFor = result.action?.kind.maximumFrameAge ?? Layout.standard.maxAge
                        if checked - capturedAt > usableFor { state.expiredFrames += 1 }
                        cadence = result.observation.hasDialogueAnchor || result.observation.hasIntertitle ? 0.08 : 0.10
                        #if targetEnvironment(simulator)
                        state.diagnostics = "[\(Int(pixels.width))×\(Int(pixels.height)), 截图 \(Int((received-capturedAt)*1000))ms, 识别 \(Int((analyzed-received)*1000))ms, 复用 \(repeated), \(result.reason)]"
                        if settings.region == .fixture && (!settings.useCloudWorld || settings.basics.chests ||
                            settings.tools.dailyReward || settings.tools.cook) {
                            let labels = result.observation.items + result.observation.pageLabels + result.observation.controls
                            state.diagnostics += " " + labels.map { "\($0.text)(\(Int($0.confidence * 100)))" }.joined(separator: ",")
                        }
                        #endif
                        state.frames += 1
                        state.elapsed = Int(checked - start)
                        // 触摸前若发生切屏，不把尚未发出的动作计入重复次数。
                        var nextPolicy = policy
                        switch nextPolicy.consider(result, stamp: stamp, now: checked, speech:speech.state(at:checked)) {
                        case .waiting(let why):
                            state.status = why
                        case .preview(let action):
                            state.responses.record(action.kind, start: loopStart, received: received, analyzed: analyzed,
                                                   delivered: nil, reused: repeated)
                            state.proposed += 1
                            state.status = "只观察 · \(action.kind.title)"
                        case .tap(let action):
                            guard armed else { throw PhoneFailure("未启用点击") }
                            let current = device.displayGeometry()
                            guard let freshSpace = try? Self.space(device, current, pixels),
                                  current.orientation == geometry.orientation,
                                  current.toFixed == geometry.toFixed,
                                  stamp.stillValid(bundle: target, current: freshSpace,
                                                   generation: device.generation(), now: self.now, locked: device.screenLocked()),
                                  self.valid(revision) else {
                                pause("画面或前台已变化，本次点按已取消")
                                return
                            }
                            let point = try space.touch(action.point)
                            let finger: [PKTouchPoint]
                            if let end = action.dragEnd {
                                guard action.kind == .walkChest, settings.tools.walkToChest,
                                      abs(end.x - action.point.x) < 0.043, end.y < action.point.y,
                                      action.point.y-end.y <= 0.055 else { throw PhoneFailure("摇杆范围不正确，已停止") }
                                let moved = try space.touch(end)
                                finger = [PKTouchPoint.at(point,offset:0), PKTouchPoint.at(moved,offset:0.065),
                                          PKTouchPoint.at(moved,offset:0.23)]
                            } else {
                                finger = [PKTouchPoint.at(point, offset: 0), PKTouchPoint.at(point, offset: 0.04)]
                            }
                            let dispatchStart = self.now
                            let outcome = device.gameTouch([finger], timeout: 2, geometry: geometry) {
                                // 在原生窗口复核之后再查一次前台。期间切走、改设置、超时或停止都不提交触摸。
                                let front = device.frontBundleID()
                                let panel = device.displayGeometry()
                                guard panel.orientation == geometry.orientation, panel.toFixed == geometry.toFixed,
                                      let finalSpace = try? Self.space(device, panel, pixels) else { return false }
                                let locked = device.screenLocked()
                                if settings.tools.waitForSpeech && [.advance,.choose,.hangoutSkip].contains(action.kind),
                                   speech.state(at:self.now) != .quiet { return false }
                                if self.now - capturedAt > action.kind.maximumFrameAge { return false }
                                return stamp.stillValid(bundle: front, current: finalSpace, generation: device.generation(),
                                                        now: self.now, locked: locked) && self.valid(revision)
                            }
                            let delivered = self.now
                            if outcome.delivery == .notSent {
                                if checked - capturedAt <= usableFor && self.now - capturedAt > usableFor {
                                    state.expiredFrames += 1
                                }
                                pause("系统未发出点按，等待重新确认游戏画面")
                                return
                            }
                            #if !targetEnvironment(simulator)
                            // A lost acknowledgment may still mean that the food was consumed.
                            // Persist only the time, never the food name or screen.
                            if action.kind == .useFood || action.kind == .recovery {
                                UserDefaults.standard.set(Date(),forKey:Self.lastFoodKey)
                            }
                            #endif
                            guard outcome.delivery == .sent else {
                                // 回包丢失时不重发，避免双击。
                                state.failure = .uncertainTouch
                                throw PhoneFailure("无法确认触摸派发，已停止（\(outcome.code ?? "unknown")）")
                            }
                            state.proposed += 1
                            clearCache()
                            // The previous line's silence is not evidence about the next line.
                            // Require new audio after each delivered dialogue action.
                            if settings.tools.waitForSpeech && [.advance,.choose,.hangoutSkip].contains(action.kind) {
                                speech.disarm()
                            }
                            nextPolicy.delivered(action, at: delivered)
                            state.touchTime += delivered - dispatchStart
                            state.responses.record(action.kind, start: loopStart, received: received, analyzed: analyzed,
                                                   delivered: delivered, reused: repeated)
                            state.sent += 1
                            state.status = "已发送 · \(action.kind.title)"
                        }
                        policy = nextPolicy
                        update(state)
                    }
                    // 一轮读屏本身已经较慢时，不再在它之后固定睡 200 ms。
                    let finished = self.now
                    let remaining = max(cadence - (finished - loopStart), policy.pickupRefreshDelay(at: finished))
                    self.waitForNextFrame(remaining, revision: revision)
                }
                state.status = "已停止"
            } catch {
                state.status = error.localizedDescription
                if state.failure == nil { state.failure = state.access == .verified ? .unreadable : .preparation }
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
