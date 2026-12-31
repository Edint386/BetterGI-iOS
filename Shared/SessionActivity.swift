import ActivityKit
import AppIntents
import Foundation

struct SessionActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        enum Phase: String, Codable {
            case preparing, waiting, working, paused, ended
            var label: String {
                switch self {
                case .preparing: "准备中"
                case .waiting: "等待游戏"
                case .working: "运行中"
                case .paused: "已暂停"
                case .ended: "已结束"
                }
            }
        }
        var phase: Phase
        var skillEnd: Date?
        var burstEnd: Date?
    }

    let sessionID: String
    let armed: Bool
    let started: Date
}

struct StopMonitoring: LiveActivityIntent {
    static var title: LocalizedStringResource = "停止本轮运行"
    static var isDiscoverable: Bool { false }
    static var openAppWhenRun: Bool { false }
    @Parameter(title: "会话") var sessionID: String
    @MainActor static var stopHandler: ((String) -> Void)?

    init() {}
    init(sessionID: String) { self.sessionID = sessionID }

    @MainActor func perform() async throws -> some IntentResult {
        Self.stopHandler?(sessionID)
        return .result()
    }
}
