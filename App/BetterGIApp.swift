import SwiftUI
import TouchCore

@main
struct BetterGIApp: App {
    @StateObject private var run = RunController()
    @Environment(\.scenePhase) private var phase
    @State private var tab = 0

    var body: some Scene {
        WindowGroup {
            TabView(selection: $tab) {
                HomeView(tab: $tab).tabItem { Label("助手", systemImage: "viewfinder") }.tag(0)
                CalibrationView().tabItem { Label("标定", systemImage: "scope") }.tag(1)
                PreferencesView().tabItem { Label("设置", systemImage: "slider.horizontal.3") }.tag(2)
            }
            .tint(.jade)
            .environmentObject(run)
            .environmentObject(run.keeper)
            .fullScreenCover(isPresented: $run.showSetup) {
                DeviceSetupView()
                    .environmentObject(run)
                    .environmentObject(run.keeper)
                    .interactiveDismissDisabled()
            }
            .onChange(of: phase) { _, next in run.sceneChanged(next) }
            #if BGI_SETUP_QA && DEBUG && targetEnvironment(simulator)
            .task { await SetupIntegration.run(run) }
            #endif
        }
    }
}

extension Color {
    static let jade = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.34, green: 0.87, blue: 0.76, alpha: 1)
            : UIColor(red: 0.025, green: 0.41, blue: 0.37, alpha: 1)
    })
    static let deep = Color(red: 0.02, green: 0.25, blue: 0.24)
    static let sea = Color(red: 0.04, green: 0.46, blue: 0.40)
    static let mintLight = Color(red: 0.68, green: 0.97, blue: 0.86)
}

struct CardStyle: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(18)
            .background(Color(uiColor: .secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

struct FeatureRow: View {
    let icon: String
    let title: String
    let detail: String
    @Binding var enabled: Bool

    var body: some View {
        Toggle(isOn: $enabled) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .medium)).foregroundStyle(Color.jade)
                    .frame(width: 40, height: 40)
                    .background(Color.jade.opacity(0.10), in: RoundedRectangle(cornerRadius: 13))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.body.weight(.medium))
                    Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityIdentifier(title)
    }
}

struct StatusCard: View {
    @EnvironmentObject var run: RunController
    private var state: SessionUpdate { run.state }
    private var title: String {
        if state.running && state.paused { return run.armed ? "点击已暂停" : "观察已暂停" }
        if state.running { return run.armed ? "正在运行" : "只观察" }
        if state.frames > 0 { return "本轮结束" }
        if case .failed = run.access { return "检查设备权限" }
        if run.access != .verified { return "等待验证" }
        return run.canTap ? "准备就绪" : "等待标定"
    }

    private var explanation: String {
        if state.status != "等待开始" { return state.status }
        if case .failed = run.access { return run.access.guidance }
        if run.access != .verified { return "可在设备准备中验证 UI 自动化，或在开始时按系统提示授权。" }
        return run.canTap ? "自动化已验证，可先用「只观察」核对识别结果。" : "可先导入截图，查看识别位置。"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Label(run.settings.region.label + "  ·  横屏触控", systemImage: "iphone.landscape")
                    .font(.subheadline.weight(.medium)).foregroundStyle(Color.mintLight)
                Spacer()
                Image(systemName: "lock.shield").font(.callout)
                Text("本机识别").font(.caption)
            }
            Text(title).font(.system(size: 30, weight: .bold, design: .rounded))
            Text(explanation)
                .font(.subheadline).foregroundStyle(.white.opacity(0.88))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("sessionStatus")
            Divider().overlay(.white.opacity(0.25))
            HStack(spacing: 0) {
                metric("已看画面", state.frames)
                metric("建议点击", state.proposed)
                metric("已发触摸", state.sent)
            }
            if state.displayPauses > 0 {
                Text("画面重检 \(state.displayPauses) 次 · \(state.lastDisplayIssue)")
                    .font(.caption).foregroundStyle(.white.opacity(0.92))
                    .accessibilityIdentifier("displayPauses")
            }
            if state.frames > 0 {
                Text(state.timings)
                    .font(.caption2.monospacedDigit()).foregroundStyle(.white.opacity(0.92))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("frameTimings")
            }
        }
        .padding(20)
        .foregroundStyle(.white)
        .background {
            ZStack(alignment: .trailing) {
                LinearGradient(colors: [.deep, .sea], startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: "viewfinder.circle")
                    .font(.system(size: 182, weight: .ultraLight))
                    .foregroundStyle(.white.opacity(0.07)).offset(x: 45, y: 8)
            }.clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .accessibilityElement(children: .contain)
    }

    private func metric(_ name: String, _ n: Int) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(n)").font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit()
            Text(name).font(.caption).foregroundStyle(Color.mintLight)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct HomeView: View {
    @EnvironmentObject var run: RunController
    @EnvironmentObject var keeper: SessionBackground
    @Binding var tab: Int
    @State private var confirm = false
    @State private var instructions = false
    private var disabled: Bool { !run.settings.hasActions || run.access.inProgress || keeper.testing }
    private var confirmationText: String {
        let active = run.activeSettings
        let options = active.basics.enabledTitles + active.tools.names
        let world = active.needsWorld && run.worldPreset ? "使用云·原神 Duo 大世界预设。" : ""
        let pickup = active.pickupEnabled ? "拾取模式为「\(active.tools.lootMode.title)」。" : ""
        let extra = options.isEmpty ? "" : "本轮额外启用" + options.joined(separator: "、") + "。"
        let skipped = run.unmarked.isEmpty ? "" : "暂停未标记的" + run.unmarked.map(\.title).joined(separator: "、") + "。"
        let map = active.basics.teleport && active.basics.selectTeleportPoint && active.cloudWorldAvailable(on: run.screenSize)
            ? "重叠列表将选首个识别到的传送点。" : ""
        let support = keeper.mode == .mixedAudio ? "本轮启用静音混音后台支持。" : ""
        var details = support + world + pickup + extra + map + skipped
        if active.canPickAll { details += "有多件掉落时会点列表上方，可能拾取全部物品。" }
        if active.dialogueEnabled && active.choiceEnabled && !active.tools.hangout &&
            active.basics.choiceOrder == .random {
            details += "没有命中优先规则时，将随机选择普通对白。"
        }
        if active.tools.turnIn { details += "可能实际交付指定物品。" }
        if active.tools.autoFood { details += "可能消耗\(active.tools.foodName)。" }
        if active.tools.lowHealth { details += "红血时会尝试使用已标记的营养袋，可能消耗食物。" }
        if active.opensMail || active.opensPass || (active.tools.autoFood && active.tools.openBag) {
            details += "可能从大世界自动打开已启用的页面。"
        }
        if active.tools.walkToChest { details += "可能短推摇杆。" }
        if active.tools.pot != .off {
            if active.tools.placePot { details += "将尝试从背包放置尘歌壶。" }
            details += "本轮只会尝试\(active.tools.pot.title)尘歌壶一次。"
        }
        if active.tools.waitForSpeech { details += "本轮将申请共享系统声音。" }
        return details + "只在全屏横向游戏内操作，直至手动停止。切出暂停，返回自动继续，改动的设置会生效。系统可能提前结束后台任务。存在误触及账号处罚风险。"
    }

    private var pickupHint: String {
        guard run.worldReady else { return "待标记大世界图标 · 仅预览" }
        let source = run.worldPreset ? "云·原神 Duo 预设" : "已标定大世界"
        let mode = run.settings.tools.lootMode
        if run.worldPreset && mode == .batch && !run.settings.basics.excludedItems.isEmpty {
            return "已设不拾取名单 · 逐件拾取"
        }
        return run.worldPreset && mode != .allow ? "\(source) · \(mode.title)" : "\(source) · 白名单 \(run.settings.pickupNames.count) 种"
    }

    private var summary: String {
        let names = run.settings.basics.enabledTitles + run.settings.tools.names
        return names.isEmpty ? "宝箱、调查、传送与奖励" : names.joined(separator: " · ")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    StatusCard()
                    if run.state.running {
                        HStack {
                            Label(keeper.summary, systemImage: keeper.active ? "waveform" : "timer")
                            Spacer()
                            if keeper.active {
                                Text(run.activityVisible ? "实时活动已启动" : "实时活动未显示")
                            }
                        }
                        .font(.footnote).foregroundStyle(.secondary)
                        .accessibilityIdentifier("runBackgroundStatus")
                    } else if case .failed = run.access {
                        Button { run.showSetup = true } label: {
                            Label("检查设备准备与 UI 自动化", systemImage: "exclamationmark.triangle")
                        }
                        .accessibilityIdentifier("fixAutomation")
                    }
                    VStack(alignment: .leading, spacing: 15) {
                        FeatureRow(icon: "shippingbox", title: "自动拾取",
                                   detail: pickupHint,
                                   enabled: $run.settings.pickupEnabled)
                        Divider()
                        FeatureRow(icon: "text.bubble", title: "推进剧情",
                                   detail: (run.settings.basics.advanceDialogue ? (run.duoPreset ? "Duo 预设 · " : "") : "手动推进 · ") +
                                       (run.settings.tools.hangout ? "按邀约路线选择" :
                                        run.settings.choiceEnabled ? run.settings.basics.choiceOrder.name : "遇到选项时停下"),
                                   enabled: $run.settings.dialogueEnabled)
                    }
                    .modifier(CardStyle())
                    NavigationLink {
                        BasicSettingsView()
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "square.grid.2x2.fill")
                                .font(.title3).foregroundStyle(Color.jade)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("常用功能").font(.headline)
                                Text(summary).font(.caption).foregroundStyle(.secondary)
                                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer()
                            let count = run.settings.basics.enabledTitles.count + run.settings.tools.names.count
                            if count > 0 {
                                Text("\(count)")
                                    .font(.subheadline.bold()).foregroundStyle(Color.jade)
                                    .padding(.horizontal, 9).padding(.vertical, 4)
                                    .background(Color.jade.opacity(0.1), in: Capsule())
                            }
                            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary)
                        }
                        .modifier(CardStyle())
                    }.buttonStyle(.plain)
                        .accessibilityIdentifier("basicSettings")
                    NavigationLink { DailySettingsView() } label: {
                        HStack(spacing:12) {
                            Image(systemName:"sun.max.fill").foregroundStyle(Color.jade)
                            VStack(alignment:.leading,spacing:3) {
                                Text("日常与探索").font(.headline)
                                Text("委托、邀约、交付、食物与技能冷却").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName:"chevron.right").font(.footnote).foregroundStyle(.tertiary)
                        }.modifier(CardStyle())
                    }.buttonStyle(.plain).accessibilityIdentifier("dailyHome")
                    if !run.unmarked.isEmpty {
                        Button { tab = 1 } label: {
                            Label("待标记 · " + run.unmarked.map(\.title).joined(separator: "、"), systemImage: "scope")
                                .font(.footnote.weight(.medium))
                        }
                    }
                    if run.state.running {
                        Button(role: .destructive) { run.stop() } label: {
                            Label("停止运行", systemImage: "stop.fill").frame(maxWidth: .infinity)
                        }.buttonStyle(.borderedProminent).controlSize(.large).tint(.red)
                        Text("可直接调整设置，切回游戏后自动继续。iOS 仍可能结束后台任务。").font(.footnote).foregroundStyle(.secondary)
                    } else {
                        HStack(spacing: 12) {
                            Button { run.start(armed: false) } label: {
                                Label("只观察", systemImage: "eye").frame(maxWidth: .infinity)
                            }.buttonStyle(.bordered)
                            Button { confirm = true } label: {
                                Label("开始点击", systemImage: "hand.tap").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(!run.canTap)
                            .accessibilityIdentifier("startTouch")
                        }
                        .controlSize(.large).disabled(disabled)
                        Text(keeper.mode == .mixedAudio ? "本轮使用静音混音维持后台，可能增加耗电。只观察不会点按。" : "系统可能提前结束任务。需要长时间使用时，可在设置里选择「持续运行」。")
                            .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        if let end = run.lastEnd, !end.completed {
                            Label(end.message, systemImage: "info.circle")
                                .font(.footnote).foregroundStyle(.secondary)
                                .accessibilityIdentifier("lastSessionEnd")
                        }
                    }
                    if !run.recent.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("本轮记录").font(.headline)
                                Spacer()
                                if !run.state.responses.entries.isEmpty {
                                    NavigationLink {
                                        ResponseHistoryView(history: run.state.responses, frames: run.state.frames)
                                    } label: {
                                        Label("耗时明细", systemImage: "timer").font(.subheadline)
                                    }.accessibilityIdentifier("responseHistory")
                                }
                            }
                            ForEach(Array(run.recent.enumerated()), id: \.offset) { _, line in
                                Text(line).font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }.modifier(CardStyle())
                    }
                }.padding(.horizontal, 18).padding(.vertical, 12).frame(maxWidth: 650)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("BetterGI for iOS")
            .toolbar {
                Button { instructions = true } label: { Image(systemName: "questionmark.circle") }
                    .accessibilityLabel("使用说明")
            }
            .sheet(isPresented: $instructions) { HelpView() }
            .confirmationDialog("启用本轮真实点击？", isPresented: $confirm, titleVisibility: .visible) {
                Button("确认开始") { run.start(armed: true) }
                Button("取消", role: .cancel) {}
            } message: {
                Text(confirmationText)
            }
        }
    }
}
