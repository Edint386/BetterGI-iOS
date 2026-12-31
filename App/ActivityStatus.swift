import ActivityKit
import Foundation

/// 仅混音模式使用。系统管理模式由 iOS 自己展示持续处理任务。
@MainActor
final class ActivityStatus {
    private var activity: Activity<SessionActivity>?
    private var phase = SessionActivity.ContentState.Phase.ended
    private var skillEnd: Date?
    private var burstEnd: Date?
    private var updateTask: Task<Void, Never>?

    init() {
        let old = Activity<SessionActivity>.activities
        Task {
            for item in old { await item.end(nil, dismissalPolicy: .immediate) }
        }
    }

    func begin(id: UUID, armed: Bool, stop: @escaping () -> Void) -> Bool {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return false }
        let key = id.uuidString
        let attributes = SessionActivity(sessionID: key, armed: armed, started: Date())
        let content = ActivityContent(state: SessionActivity.ContentState(phase: .preparing), staleDate: nil)
        do {
            activity = try Activity.request(attributes: attributes, content: content)
            phase = .preparing
            StopMonitoring.stopHandler = { requestedID in
                if key == requestedID { stop() }
            }
            return true
        } catch {
            return false
        }
    }

    func receive(_ update: SessionUpdate) {
        guard let activity else { return }
        let next: SessionActivity.ContentState.Phase
        if update.paused {
            next = update.frames == 0 ? .waiting : .paused
        } else {
            next = update.frames == 0 ? .preparing : .working
        }
        let skill = next == .working ? update.skillEnd : nil
        let burst = next == .working ? update.burstEnd : nil
        guard next != phase || skill != skillEnd || burst != burstEnd else { return }
        phase = next
        skillEnd = skill
        burstEnd = burst
        updateTask?.cancel()
        updateTask = Task {
            guard !Task.isCancelled else { return }
            await activity.update(ActivityContent(state: .init(phase: next,skillEnd:skill,burstEnd:burst), staleDate:nil))
        }
    }

    func finish() {
        StopMonitoring.stopHandler = nil
        updateTask?.cancel()
        updateTask = nil
        guard let activity else { return }
        self.activity = nil
        phase = .ended
        skillEnd = nil
        burstEnd = nil
        Task {
            await activity.end(ActivityContent(state: .init(phase: .ended), staleDate: nil), dismissalPolicy: .immediate)
        }
    }
}
