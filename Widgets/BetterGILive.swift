import ActivityKit
import SwiftUI
import WidgetKit

@main
struct BetterGILive: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SessionActivity.self) { context in
            HStack(spacing: 13) {
                icon(context).font(.title)
                VStack(alignment: .leading, spacing: 5) {
                    Text("BetterGI for iOS").font(.headline)
                    Text(description(context)).font(.subheadline).foregroundStyle(.secondary)
                    counters(context)
                }
                Spacer()
                stopButton(context)
            }
            .padding()
            .activityBackgroundTint(Color(red: 0.02, green: 0.18, blue: 0.18))
            .activitySystemActionForegroundColor(.white)
            .environment(\.colorScheme, .dark)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack { icon(context); Text("BGI 手机版").font(.headline) }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.attributes.started, style: .timer).monospacedDigit().frame(maxWidth: 88)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text(description(context)).font(.subheadline)
                        Spacer()
                        counters(context)
                        stopButton(context)
                    }
                }
            } compactLeading: {
                icon(context)
            } compactTrailing: {
                if let timer = context.state.skillEnd ?? context.state.burstEnd {
                    countdown(timer).font(.caption2).foregroundStyle(.mint)
                } else {
                    Text(context.state.phase.label).font(.caption2).foregroundStyle(.mint)
                }
            } minimal: {
                icon(context)
            }
        }
    }

    private func description(_ context: ActivityViewContext<SessionActivity>) -> String {
        (context.attributes.armed ? "自动点击" : "只观察") + " · " + context.state.phase.label
    }

    private func countdown(_ date:Date) -> some View {
        Text(timerInterval: date.addingTimeInterval(-100)...date, countsDown:true)
            .monospacedDigit().frame(width:42)
    }
    @ViewBuilder private func counters(_ context:ActivityViewContext<SessionActivity>) -> some View {
        if context.state.skillEnd != nil || context.state.burstEnd != nil {
            HStack(spacing:4) {
                if let end = context.state.skillEnd { Text("战技"); countdown(end) }
                if let end = context.state.burstEnd { Text("爆发"); countdown(end) }
            }.font(.caption).foregroundStyle(.mint)
        }
    }

    private func icon(_ context: ActivityViewContext<SessionActivity>) -> some View {
        Image(systemName: context.state.phase == .working ? "viewfinder" : "pause.circle")
            .foregroundStyle(.mint)
    }

    private func stopButton(_ context: ActivityViewContext<SessionActivity>) -> some View {
        Button(intent: StopMonitoring(sessionID: context.attributes.sessionID)) {
            Label("停止", systemImage: "stop.fill").font(.subheadline.weight(.medium))
        }
        .buttonStyle(.borderedProminent).tint(.red)
    }
}
