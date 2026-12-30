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
                let start = self.now
                var entered = false
                var foregroundAt: Double?
                state.status = "请在 15 秒内切换到原神横屏界面"
                update(state)
                while !self.cancelled && self.now - start < Double(seconds) {
                    guard !device.screenLocked() else { throw PhoneFailure("设备已锁定，已停止") }
                    guard device.frontBundleID() == target else {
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
                        if visibleFor < 1.2 {
                            Thread.sleep(forTimeInterval: 0.2)
                            continue
                        }
                    }
                    try autoreleasepool {
                        let capturedAt = self.now
                        let generation = device.generation()
                        var error: NSString?
                        guard let data = device.screenshot(&error) else {
                            if !entered, let code = error as String?,
                               ["target_pane_unconfirmed", "target_display_unavailable"].contains(code) { return }
                            throw PhoneFailure("无法读取游戏画面（\(error ?? "unknown")），已停止")
                        }
                        let received = self.now
                        let image = try Detector.decode(data, maxPixels: settings.livePixelLimit)
                        let pixels = CGSize(width: image.width, height: image.height)
                        let geometry = device.displayGeometry()
                        if !entered && (pixels.width <= pixels.height || !device.viewport.isNull ||
                            geometry.bounds.width <= geometry.bounds.height) { return }
                        let space = try Self.space(device, geometry, pixels)
                        entered = true
                        let stamp = FrameStamp(target: target, space: space, generation: generation, capturedAt: capturedAt)
                        guard device.frontBundleID() == target, !self.cancelled else {
                            throw PhoneFailure("前台应用变化，已停止")
                        }
                        let result: Analysis
                        let repeated = previousSpace == space && previousData == data
                        if repeated, let previousAnalysis {
                            result = previousAnalysis
                        } else {
                            result = try Detector.analyze(image, settings: settings)
                            previousAnalysis = result
                            previousData = data
                            previousSpace = space
                        }
                        #if targetEnvironment(simulator)
                        state.diagnostics = "[\(Int(pixels.width))×\(Int(pixels.height)), 截图 \(Int((received-capturedAt)*1000))ms, 处理 \(Int((self.now-received)*1000))ms, 复用 \(repeated), \(result.reason)]"
                        #endif
                        state.frames += 1
                        state.elapsed = Int(self.now - start)
                        switch policy.consider(result, stamp: stamp, now: self.now) {
                        case .waiting(let why):
                            state.status = why
                        case .preview(let action):
                            state.proposed += 1
                            state.status = "只观察 · \(action.kind.title)"
                        case .tap(let action):
                            guard armed else { throw PhoneFailure("未启用点击") }
                            let current = device.displayGeometry()
                            let freshSpace = try Self.space(device, current, pixels)
                            guard current.orientation == geometry.orientation,
                                  current.toFixed == geometry.toFixed,
                                  stamp.stillValid(bundle: device.frontBundleID(), current: freshSpace,
                                                   generation: device.generation(), now: self.now, locked: device.screenLocked()),
                                  !self.cancelled, self.now - start < Double(seconds) else {
                                throw PhoneFailure("画面或触屏状态发生变化，本次操作已取消")
                            }
                            let point = try space.touch(action.point)
                            let finger = [PKTouchPoint.at(point, offset: 0), PKTouchPoint.at(point, offset: 0.05)]
                            let outcome = device.touch([finger], timeout: 2, geometry: geometry)
                            guard outcome.delivery == .sent else {
                                // 回包丢失时不重发，避免双击。
                                throw PhoneFailure("无法确认触摸派发，已停止（\(outcome.code ?? "unknown")）")
                            }
                            state.proposed += 1
                            previousAnalysis = nil
                            previousData = nil
                            state.sent += 1
                            state.status = "已发送 · \(action.kind.title)"
                        }
                        update(state)
                    }
                    Thread.sleep(forTimeInterval: 0.20)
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
