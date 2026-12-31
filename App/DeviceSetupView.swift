import SwiftUI
import CoreLocation
import TouchCore

/// 开发者服务可用时直接验证。重启后的本机恢复独立于日常的三步设置。
struct DeviceSetupView: View {
    private enum Step: Int, CaseIterable {
        case developer, automation, background
        var name: String {
            switch self {
            case .developer: "开发者模式"
            case .automation: "UI 自动化"
            case .background: "后台运行"
            }
        }
        var symbol: String {
            switch self {
            case .developer: "iphone.gen3"
            case .automation: "hand.tap"
            case .background: "waveform"
            }
        }
        var title: String {
            switch self {
            case .developer: "准备这台 iPhone"
            case .automation: "允许 UI 自动化"
            case .background: "选择后台运行方式"
            }
        }
    }

    @EnvironmentObject private var run: RunController
    @EnvironmentObject private var keeper: SessionBackground
    @Environment(\.scenePhase) private var phase
    @State private var step = Step.developer
    @State private var visited = false
    @State private var settingsHint = false
    @State private var openedSettings = false
    @State private var recovery = false

    private var busy: Bool { run.access.inProgress || keeper.testing }
    private var initial: Bool { !run.guideSeen }
    private var frameworkOK: Bool {
        switch run.access {
        case .frameworksReady, .opening, .systemPrompt, .verified: true
        case .failed(let code): code != "developer_framework_unavailable"
        default: false
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    ForEach(Step.allCases, id: \.rawValue) { item in
                        Button {
                            step = item
                        } label: {
                            VStack(spacing: 7) {
                                Capsule().fill(item == step ? Color.jade : Color.secondary.opacity(0.19))
                                    .frame(height: 4)
                                Text(item.name).font(.caption.weight(.semibold))
                                    .foregroundStyle(item == step ? Color.jade : Color.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("setupStep\(item.rawValue)")
                        .accessibilityAddTraits(step == item ? .isSelected : [])
                    }
                }
                .disabled(busy)
                .padding(.horizontal, 20).padding(.vertical, 10)
                .frame(maxWidth: 640)
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Image(systemName: step.symbol)
                                .font(.system(size: 23, weight: .semibold))
                                .frame(width: 44, height: 44)
                                .foregroundStyle(Color.jade)
                                .background(Color.jade.opacity(0.10), in: RoundedRectangle(cornerRadius: 13))
                            Text(step.title).font(.title2.bold()).accessibilityIdentifier("setupTitle")
                        }
                        if run.state.running {
                            Text("任务还在运行。回到游戏会自动继续。如需验证或更换后台模式，请先停止本轮。")
                                .font(.subheadline).foregroundStyle(.secondary)
                            Button("停止本轮") { run.stop() }.buttonStyle(.bordered).tint(.red)
                        }
                        switch step {
                        case .developer: developer
                        case .automation: automation
                        case .background: backgroundOptions
                        }
                        if settingsHint {
                            Text("无法直接打开设置，请手动打开 iPhone 的「设置」App。")
                                .font(.footnote).foregroundStyle(.orange)
                        }
                    }
                    .frame(maxWidth: 600, alignment: .leading)
                    .padding(20).frame(maxWidth: .infinity)
                }
                .id(step)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    footer.padding(.horizontal, 20).padding(.vertical, 10)
                        .frame(maxWidth: 640).frame(maxWidth: .infinity).background(.regularMaterial)
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(initial ? "首次设置" : "设备准备与后台运行")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(initial ? "稍后设置" : "关闭") { run.dismissSetup() }
                        .disabled(busy).accessibilityIdentifier("dismissSetup")
                }
            }
        }
        .tint(.jade)
        .sheet(isPresented: $recovery, onDismiss: {
            if run.access == .verified { step = .automation }
        }) { RecoveryView() }
        .onAppear {
            guard !visited else { return }
            visited = true
            keeper.refresh()
            if !initial {
                if case .failed(let code) = run.access {
                    step = code == "developer_framework_unavailable" ? .developer : .automation
                } else if run.state.running || run.access == .verified || run.lastVerified != nil {
                    step = .background
                }
            }
            if phase == .active && step == .developer && run.access == .idle {
                run.checkDevice(automation: false)
            }
        }
        .onChange(of: phase) { _, next in
            if next == .active && !recovery {
                keeper.refresh()
                if (step == .developer && run.access == .idle) || (openedSettings && step != .background) {
                    run.checkDevice(automation: false)
                }
                openedSettings = false
            }
        }
        .onChange(of: step) { _, _ in settingsHint = false }
        .onDisappear { keeper.endTest() }
    }

    private var developer: some View {
        Group {
            Text("BetterGI for iOS 需要系统开发者服务才能读取界面。现在只检查框架，不会启动自动化。")
                .font(.subheadline).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 12) {
                checkLine(frameworkOK ? "开发者框架可用" : run.access.title,
                          ok: frameworkOK, pending: run.access == .checkingFrameworks)
                Text(frameworkOK ? "这次开机无需电脑或回环。下一步验证 UI 自动化。" : "如果手机刚刚重启，可以在本机恢复开发者服务。")
                    .font(.subheadline).foregroundStyle(.secondary)
                HStack(spacing: 20) {
                    Button { recovery = true } label: {
                        Label("手机恢复", systemImage: "iphone.gen3")
                    }.accessibilityIdentifier("setupRecovery")
                    Button("重新检查") { run.checkDevice(automation: false) }
                        .accessibilityIdentifier("retryFrameworks")
                }.disabled(run.state.running || busy)
            }.modifier(CardStyle())
            VStack(alignment: .leading, spacing: 14) {
                instruction(1, "打开「设置 → 隐私与安全性 → 开发者模式」。")
                instruction(2, "开启后按系统提示重启，解锁并确认开启。")
                instruction(3, "iOS 27 可提前在「手机恢复」配对。若找不到开发者模式入口，连接 Mac，在 Xcode 设备窗口完成信任和设备准备。")
                settingsButton(appOnly: false)
            }.modifier(CardStyle())
        }
    }

    private var automation: some View {
        Group {
            Text("验证只检查系统界面，不发送点按，不保存截图。开始任务时会再次检查。")
                .font(.subheadline).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 10) {
                checkLine(run.access == .frameworksReady ? "本次尚未验证 UI 自动化" : run.access.title,
                          ok: run.access == .verified, pending: run.access.inProgress)
                if run.access == .verified {
                    Text("会话可读。验证已结束，启动任务时会再次核实。")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Button("重新验证") { run.checkDevice(automation: true) }
                        .disabled(run.state.running || busy)
                } else {
                    Text(run.access.guidance).font(.subheadline).foregroundStyle(.secondary)
                    if case .failed(let code) = run.access {
                        Text(verbatim: code).font(.caption.monospaced()).foregroundStyle(.secondary)
                    }
                    if let date = run.lastVerified {
                        Text("上次验证通过于 \(date.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }.modifier(CardStyle())
            VStack(alignment: .leading, spacing: 13) {
                instruction(1, "在「设置 → 开发者」打开「启用 UI 自动化」。没有该开关时可直接验证。")
                instruction(2, "回到助手点「验证 UI 自动化」。锁屏密码只在 iOS 系统界面输入。")
                settingsButton(appOnly: false)
            }.modifier(CardStyle())
        }
    }

    private var backgroundOptions: some View {
        Group {
            VStack(spacing: 14) {
                modeRow(.mixedAudio, "适合持续检测。手动开始后静音混播，切出游戏只暂停识别。可能增加耗电，不用麦克风。")
                Divider()
                modeRow(.system, "由 iOS 分配后台时间。不播放音频，不使用定位。系统可能提前结束本轮。")
            }.modifier(CardStyle()).disabled(run.state.running || busy)

            if keeper.mode == .mixedAudio {
                VStack(alignment: .leading, spacing: 12) {
                    Button {
                        keeper.testAudio()
                    } label: {
                        Label(keeper.testing ? "正在测试…" : "测试静音音频", systemImage: "waveform")
                    }
                    .accessibilityIdentifier("testAudio")
                    .disabled(run.state.running || busy)
                    if keeper.testing { ProgressView().tint(.jade) }
                    if let ok = keeper.testPassed {
                        Text(ok ? "音频通道可用，测试已停止。" : "音频通道未启动。请结束通话或断开音频设备后重试。")
                            .font(.footnote).foregroundStyle(.secondary).accessibilityIdentifier("audioResult")
                    }
                    Divider()
                    Toggle("音频中断时用定位辅助", isOn: Binding(get: { keeper.locationOptIn },
                                                       set: { keeper.optIntoLocation($0) }))
                        .disabled(run.state.running || busy).accessibilityIdentifier("locationBackup")
                    Text("可选。仅在本轮音频不可用且已授权「始终」时请求定位更新，恢复或停止后关闭。不读取、保存或上传坐标，无需精确位置。")
                        .font(.footnote).foregroundStyle(.secondary)
                    if keeper.locationOptIn {
                        LabeledContent("定位权限", value: keeper.locationDescription)
                            .font(.subheadline)
                        if keeper.authorization == .notDetermined ||
                            (keeper.authorization == .authorizedWhenInUse && !keeper.askedAlways) {
                            Button(keeper.authorization == .notDetermined ? "申请使用期间定位" : "申请始终允许") {
                                keeper.askLocation()
                            }.accessibilityIdentifier("askLocation").disabled(run.state.running || busy)
                        } else if keeper.authorization != .authorizedAlways {
                            Text("请在系统设置中将定位改为「始终」，也可关闭辅助继续使用。")
                                .font(.footnote).foregroundStyle(.secondary)
                            settingsButton(appOnly: true)
                        }
                    }
                }.modifier(CardStyle())
            }

            VStack(alignment: .leading, spacing: 10) {
                LabeledContent("后台 App 刷新", value: refreshText)
                LabeledContent("实时活动", value: keeper.activitiesEnabled ? "已允许" : "未允许")
                LabeledContent("低电量模式", value: keeper.lowPower ? "开启" : "关闭")
                Text("持续运行时，系统如分配后台刷新机会，助手会检查本轮音频。实时活动用于显示状态和停止任务。可在「设置 → 通用 → 后台 App 刷新」及本 App 的设置中调整。")
                    .font(.footnote).foregroundStyle(.secondary)
                settingsButton(appOnly: true)
            }.modifier(CardStyle())
            Text("无论选择哪种方式，强制退出、系统终止或授权失效都可能结束任务。停止后不会自动重新开始。")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var refreshText: String {
        switch keeper.refreshStatus {
        case .available: keeper.refreshScheduled ? "已申请刷新" : "可用"
        case .restricted: "受系统限制"
        case .denied: "未开启"
        @unknown default: "未知"
        }
    }

    private func modeRow(_ option: BackgroundMode, _ detail: String) -> some View {
        let selected = keeper.mode == option
        return Button { keeper.select(option) } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3).foregroundStyle(selected ? Color.jade : Color.secondary)
                VStack(alignment: .leading, spacing: 5) {
                    Text(option.title).font(.headline).foregroundStyle(.primary)
                    Text(detail).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityIdentifier("mode.\(option.rawValue)")
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func instruction(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: "\(n).circle.fill").font(.title3).foregroundStyle(Color.jade)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.subheadline)
    }

    private func checkLine(_ text: String, ok: Bool, pending: Bool) -> some View {
        HStack(spacing: 10) {
            if pending { ProgressView().tint(.jade) }
            else { Image(systemName: ok ? "checkmark.circle.fill" : "info.circle").foregroundStyle(ok ? Color.jade : Color.orange) }
            Text(text).font(.headline).accessibilityIdentifier("verificationStatus")
            Spacer(minLength: 0)
        }
    }

    private func settingsButton(appOnly: Bool) -> some View {
        Button {
            openedSettings = true
            let target = appOnly ? UIApplication.openSettingsURLString : "App-prefs:"
            guard let url = URL(string: target) else { settingsHint = true; return }
            UIApplication.shared.open(url) { success in
                if !success { settingsHint = true; openedSettings = false }
            }
        } label: {
            Label(appOnly ? "打开 App 设置" : "打开系统设置", systemImage: "arrow.up.forward.app")
        }.disabled(busy)
    }

    private var footer: some View {
        VStack(spacing: 8) {
            if step == .automation && run.access != .verified && !run.state.running {
                Button { run.checkDevice(automation: true) } label: {
                    Text(run.access.inProgress ? "正在验证…" : "验证 UI 自动化").frame(maxWidth: .infinity)
                }
                    .buttonStyle(.borderedProminent)
                    .disabled(busy).accessibilityIdentifier("verifyAutomation")
                Button("先设置后台") { step = .background }.disabled(busy)
            } else {
                Button {
                    switch step {
                    case .developer: step = .automation
                    case .automation: step = .background
                    case .background: run.dismissSetup()
                    }
                } label: {
                    Text(step == .background ? (initial ? "进入助手" : "完成") : "下一步")
                        .frame(maxWidth: .infinity)
                }.buttonStyle(.borderedProminent).disabled(busy).accessibilityIdentifier("setupNext")
            }
        }.controlSize(.large)
    }
}
