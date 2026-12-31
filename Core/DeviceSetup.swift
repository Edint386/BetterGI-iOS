import Foundation

/// 只有本次原生会话成功打开并完成可读性验证，才能显示“已验证”。
public enum AutomationCheck: Equatable, Sendable {
    case idle, checkingFrameworks, frameworksReady, opening, systemPrompt, verified
    case failed(String)

    public var inProgress: Bool {
        self == .checkingFrameworks || self == .opening || self == .systemPrompt
    }

    public var title: String {
        switch self {
        case .idle: "尚未检查"
        case .checkingFrameworks: "正在检查开发者框架"
        case .frameworksReady: "开发者框架可用"
        case .opening: "正在验证 UI 自动化"
        case .systemPrompt: "等待系统授权"
        case .verified: "UI 自动化已验证"
        case .failed(let code): code == "developer_framework_unavailable" ? "未检测到开发者框架" : "尚未通过验证"
        }
    }

    public var guidance: String {
        switch self {
        case .idle: "请先确认开发者模式和设备准备状态。"
        case .checkingFrameworks: "正在检查本机的开发者服务。"
        case .frameworksReady: "下一步检查系统是否允许读取界面。"
        case .opening: "请留在助手页面。如有系统授权提示，请按提示操作。"
        case .systemPrompt: "如 iOS 要求输入锁屏密码，只在系统界面输入。取消后可手动重试。"
        case .verified: "已建立可读的自动化会话。开始任务时会重新验证。"
        case .failed(let code):
            switch code {
            case "developer_framework_unavailable":
                "确认开发者模式已开启。重启过手机时可到「开发者模式 → 手机恢复」重新准备，也可以连接 Mac 让 Xcode 准备。"
            case "screen_locked", "foreground_required":
                "请解锁 iPhone，回到助手再验证。"
            case "session_unreadable":
                "自动化会话已打开，但未能读取系统界面。请回到助手重试，必要时重新连接 Xcode。"
            case "session_timeout", "native_session_invalidated", "session_reopen_failed":
                "开发者服务暂未响应。请稍候重试，仍失败时用 Xcode 重新准备设备。"
            case "automation_api_unavailable", "session_api_unavailable", "session_reopen_api_unavailable":
                "当前系统的自动化接口不可用，请检查 iOS 与开发者工具的兼容性。"
            default:
                "检查「设置 → 开发者 → 启用 UI 自动化」。若系统没有此项，请直接在前台重试验证。"
            }
        }
    }
}

public enum BackgroundMode: String, CaseIterable, Sendable {
    case system, mixedAudio
    public var title: String { self == .system ? "系统管理" : "持续运行" }

    public static func selected(_ saved: String?) -> Self {
        guard let saved else { return .mixedAudio }
        return Self(rawValue: saved) ?? .system
    }
}

/// iOS 面板的完成结果只能由停止来源决定，不依赖中文界面文案。
public enum SessionEnd: String, Sendable {
    case manual, systemStop, activityStop, expired, denied, preparation, unreadable, uncertainTouch, interrupted

    public var completed: Bool {
        switch self {
        case .manual, .systemStop, .activityStop: true
        default: false
        }
    }

    public var message: String {
        switch self {
        case .manual: "已手动停止"
        case .systemStop: "已从系统面板停止"
        case .activityStop: "已从实时活动停止"
        case .expired: "iOS 已收回后台时间。可在设置中选择「持续运行」后重试。"
        case .denied: "iOS 未分配后台时间，请检查低电量模式和后台刷新。"
        case .preparation: "本机识别或 UI 自动化未准备好，请在前台重新验证。"
        case .unreadable: "读屏或自动化会话中断，请回到助手重新开始。"
        case .uncertainTouch: "系统未确认点按结果，为防止重复点击已停止。"
        case .interrupted: "上次任务未正常结束，系统没有留下具体原因。"
        }
    }
}

/// 仅当前用户主动开始的任务可以持有后台资源。系统唤醒绝不创建任务。
public struct BackgroundPlan: Equatable, Sendable {
    public var active: Bool
    public var audioPlaying: Bool
    public var locationOptIn: Bool
    public var alwaysGranted: Bool
    public var refreshAvailable: Bool

    public init(active: Bool, audioPlaying: Bool, locationOptIn: Bool,
                alwaysGranted: Bool, refreshAvailable: Bool) {
        self.active = active
        self.audioPlaying = audioPlaying
        self.locationOptIn = locationOptIn
        self.alwaysGranted = alwaysGranted
        self.refreshAvailable = refreshAvailable
    }

    public var needLocation: Bool { active && !audioPlaying && locationOptIn && alwaysGranted }
    public var scheduleRefresh: Bool { active && refreshAvailable }

    public func retryAudio(after elapsed: TimeInterval, interrupted: Bool) -> Bool {
        active && !audioPlaying && !interrupted && elapsed >= 60
    }
}
