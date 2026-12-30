import SwiftUI
import TouchCore

@main
struct BetterGITouchApp: App {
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
            .onChange(of: phase) { _, next in run.sceneChanged(next) }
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
        if state.running { return run.armed ? "正在运行" : "只观察" }
        return state.frames > 0 ? "本轮结束" : (run.canTap ? "准备就绪" : "等待标定")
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
            Text(state.status == "等待开始" ? "可先导入截图，查看识别位置。" : state.status)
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
    @Binding var tab: Int
    @State private var confirm = false
    @State private var instructions = false
    private var disabled: Bool { !run.settings.hasActions }
    private var confirmationText: String {
        let options = run.settings.active(armed: true, duo: run.duoPreset).basics.enabledTitles
        let extra = options.isEmpty ? "" : "本轮额外启用" + options.joined(separator: "、") + "。"
        let skipped = run.unmarked.isEmpty ? "" : "暂停未标记的" + run.unmarked.map(\.title).joined(separator: "、") + "。"
        return extra + skipped + "只在游戏全屏横向时点按，最多 \(run.settings.seconds) 秒。存在误触及账号处罚风险。返回助手可停止。"
    }

    private var summary: String {
        let names = run.settings.basics.enabledTitles
        return names.isEmpty ? "宝箱、调查、传送与奖励" : names.joined(separator: " · ")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    StatusCard()
                    VStack(alignment: .leading, spacing: 15) {
                        FeatureRow(icon: "shippingbox", title: "自动拾取",
                                   detail: run.settings.anchors[.world] == nil ? "待标记大世界图标 · 仅预览" : "只点白名单中的 \(run.settings.allowedItems.count) 种物品",
                                   enabled: $run.settings.pickupEnabled)
                        Divider()
                        FeatureRow(icon: "text.bubble", title: "推进剧情",
                                   detail: (run.duoPreset ? "Duo 预设 · " : "") + (run.settings.choiceEnabled ? run.settings.basics.choiceOrder.name : "遇到选项时停下"),
                                   enabled: $run.settings.dialogueEnabled)
                    }
                    .modifier(CardStyle()).disabled(run.state.running)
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
                            if !run.settings.basics.enabledTitles.isEmpty {
                                Text("\(run.settings.basics.enabledTitles.count)")
                                    .font(.subheadline.bold()).foregroundStyle(Color.jade)
                                    .padding(.horizontal, 9).padding(.vertical, 4)
                                    .background(Color.jade.opacity(0.1), in: Capsule())
                            }
                            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary)
                        }
                        .modifier(CardStyle())
                    }.buttonStyle(.plain).disabled(run.state.running)
                        .accessibilityIdentifier("basicSettings")
                    if !run.unmarked.isEmpty && !run.state.running {
                        Button { tab = 1 } label: {
                            Label("待标记 · " + run.unmarked.map(\.title).joined(separator: "、"), systemImage: "scope")
                                .font(.footnote.weight(.medium))
                        }
                    }
                    if run.state.running {
                        Button(role: .destructive) { run.stop() } label: {
                            Label("停止运行", systemImage: "stop.fill").frame(maxWidth: .infinity)
                        }.buttonStyle(.borderedProminent).controlSize(.large).tint(.red)
                        Text("返回助手或切离游戏即停止。").font(.footnote).foregroundStyle(.secondary)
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
                        Text("只观察不会点按。开始点击后，未标定的功能会暂停。页面功能需手动打开对应页面。")
                            .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    if !run.recent.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("本轮记录").font(.headline)
                            ForEach(Array(run.recent.enumerated()), id: \.offset) { _, line in
                                Text(line).font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }.modifier(CardStyle())
                    }
                }.padding(.horizontal, 18).padding(.vertical, 12).frame(maxWidth: 650)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("触屏助手")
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
