import CoreGraphics
import Foundation

/// 仅用于尚未产生输入的截图。已发送的触摸绝不由此重试。
public struct DisplayRecovery: Sendable {
    public enum Status: Equatable, Sendable {
        case ready
        case waiting(String)
        case stop(String)
    }

    private struct Display: Equatable, Sendable {
        let space: TouchSpace
        let generation: UInt64
        let orientation: Int
    }

    private var last: Display?
    private var candidate: Display?
    private var candidateTime: TimeInterval?
    private var start: TimeInterval?
    public private(set) var lastReason = ""
    public private(set) var interruptions = 0
    public var isWaiting: Bool { start != nil }
    private let timeout: TimeInterval?

    public init(timeout: TimeInterval? = nil) {
        self.timeout = timeout
    }

    public static func reason(for code: String) -> String? {
        switch code {
        case "target_interrupted": "游戏暂不在前台"
        case "settings_changed": "已更新设置"
        case "no_picture": "暂时没有新画面"
        case "display_changed_during_screenshot", "capture_geometry_changed": "截图期间显示区域变化"
        case "capture_panel_unconfirmed": "系统暂未确认 Duo 面板"
        case "capture_panel_changed": "Duo 面板或方向变化"
        case "capture_request_changed": "截图上下文已更新"
        case "capture_viewport_changed", "target_pane_unconfirmed": "全屏区域未确认"
        case "screenshot_does_not_match_active_display": "画面与当前面板不一致"
        case "target_display_unavailable": "暂时读不到当前屏幕"
        case "landscape_required": "等待游戏恢复全屏横向"
        default: nil
        }
    }

    public mutating func interrupt(_ code: String, now: TimeInterval) -> Status {
        guard let reason = Self.reason(for: code) else {
            return .stop("无法读取游戏画面（\(code)）")
        }
        if start == nil {
            start = now
            interruptions += 1
        }
        // Report the current issue without resetting the original recovery deadline.
        lastReason = reason
        candidate = nil
        candidateTime = nil
        if let stop = expired(at: now) { return stop }
        return .waiting("\(lastReason)，暂停点按并重新确认")
    }

    public func expired(at now: TimeInterval) -> Status? {
        guard let timeout, let start, now - start >= timeout else { return nil }
        return .stop("\(lastReason)，\(Int(timeout)) 秒内未恢复。请保持全屏横向后重新开始。")
    }

    /// 首次正常进入仍可首帧推进。发生变化后，必须收到连续两张同一布局的新鲜帧。
    public mutating func accept(_ stamp: FrameStamp, orientation: Int, now: TimeInterval,
                                layout: Layout = .standard) -> Status {
        if let stop = expired(at: now) { return stop }
        let display = Display(space: stamp.space, generation: stamp.generation, orientation: orientation)
        if let last, last.generation != display.generation {
            return .stop("自动化会话已经变化，请重新开始")
        }
        if let last, last != display, !isWaiting {
            _ = interrupt("capture_geometry_changed", now: now)
        }
        if isWaiting {
            guard stamp.capturedAt <= now, now - stamp.capturedAt <= layout.maxAge else {
                candidate = nil
                candidateTime = nil
                return .waiting("画面过期，继续确认显示区域")
            }
            guard candidate == display, let t = candidateTime, stamp.capturedAt > t,
                  stamp.capturedAt - t <= layout.maxFrameGap else {
                candidate = display
                candidateTime = stamp.capturedAt
                return .waiting("已读到横屏画面，等待下一帧确认")
            }
            start = nil
            candidate = nil
            candidateTime = nil
        }
        last = display
        return .ready
    }
}
