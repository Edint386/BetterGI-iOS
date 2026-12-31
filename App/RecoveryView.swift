import SwiftUI
import TouchCore
import UniformTypeIdentifiers

struct RecoveryView: View {
    @EnvironmentObject private var run: RunController
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var recovery = RecoveryController()
    @State private var rocket = false
    @State private var showFiles = false
    @State private var showForget = false
    @State private var showRepair = false
    @State private var settingsFailed = false

    private var blocked: Bool { recovery.busy || run.access.inProgress || run.state.running }
    private var ready: Bool {
        switch run.access {
        case .frameworksReady, .opening, .systemPrompt, .verified: true
        case .failed(let code): code != "developer_framework_unavailable"
        default: false
        }
    }

    private var plan: RecoveryPlan {
        RecoveryPlan(frameworksAvailable: ready, supportsPairing: recovery.supported,
                     imageReady: recovery.image != nil, hasRecord: recovery.saved)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if recovery.isPairing { pairing }
                    else {
                        status
                        if recovery.busy { progress }
                        preparation
                        connection
                        files
                    }
                }
                .frame(maxWidth: 600, alignment: .leading)
                .padding(20).frame(maxWidth: .infinity)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("手机恢复")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }.disabled(blocked).accessibilityIdentifier("recoveryDone")
                }
            }
        }
        .interactiveDismissDisabled(blocked)
        .tint(.jade)
        .task {
            guard !run.state.running else { return }
            if run.access == .idle || run.access == .failed("developer_framework_unavailable") {
                run.checkDevice(automation: false)
            }
            await recovery.inspect()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataWillBecomeUnavailableNotification)) { _ in
            recovery.cancel(.locked)
        }
        .onDisappear { recovery.cancel() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background, !recovery.isPairing {
                recovery.connectionMayHaveChanged()
            }
        }
        .fileImporter(isPresented: $showFiles, allowedContentTypes: [.folder]) { result in
            if case .success(let directory) = result { recovery.importImage(directory) }
        }
        .confirmationDialog("从助手移除本机配对？", isPresented: $showForget, titleVisibility: .visible) {
            Button("移除本机记录", role: .destructive) { recovery.forget() }
        } message: {
            Text("下次恢复前需要重新配对。此操作不会撤销 iOS 设置中的系统信任，也不会删除镜像。")
        }
        .confirmationDialog("重新与这台 iPhone 配对？", isPresented: $showRepair, titleVisibility: .visible) {
            Button("重新配对") { recovery.begin(.pair, run: run) }
        } message: {
            Text("完成新配对后才会替换助手保存的旧记录。")
        }
    }

    private var status: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                if run.access.inProgress { ProgressView().tint(.jade) }
                else {
                    Image(systemName: ready ? "checkmark.circle.fill" : "iphone.gen3")
                        .foregroundStyle(ready ? Color.jade : Color.secondary)
                }
                Text(run.access.title).font(.headline).accessibilityIdentifier("recoveryStatus")
            }
            if ready {
                Text("当前开发者服务可用，验证 UI 自动化无需电脑或回环。可以先配好这台手机，留到重启后再用。")
                if case .failed = run.access { Text(run.access.guidance) }
                if run.access == .systemPrompt { Text(run.access.guidance) }
            } else if recovery.supported {
                Text("先确认开发者模式已开启。在手机上配对一次，重启后解锁，连 Wi-Fi 并打开本地回环，再回这里恢复。")
            } else {
                Text(RecoveryIssue.unavailable.message)
            }
            if let error = recovery.error {
                Label(error.message, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange).accessibilityIdentifier("recoveryError")
            } else if let result = recovery.result {
                Text(result).foregroundStyle(Color.jade).accessibilityIdentifier("recoveryResult")
            }
            if !recovery.busy {
                switch plan {
                case .verifyDirectly:
                    Button {
                        recovery.clearFeedback()
                        run.checkDevice(automation: true)
                    } label: {
                        Text(run.access == .verified ? "重新验证 UI 自动化" : "验证 UI 自动化")
                            .frame(maxWidth: .infinity)
                    }.buttonStyle(.borderedProminent).disabled(blocked).accessibilityIdentifier("directVerification")
                case .restore:
                    Button { recovery.begin(.restore, run: run) } label: {
                        Text("恢复并验证 UI 自动化").frame(maxWidth: .infinity)
                    }.buttonStyle(.borderedProminent).disabled(blocked).accessibilityIdentifier("restoreAutomation")
                    Text("挂载时需联网向 Apple 验证设备和镜像。验证通过后即可关闭回环，助手不会自动开始游戏操作。")
                        .font(.footnote)
                case .needImage: Text("请先导入下方的开发者镜像。")
                case .needPairing: Text("本机镜像已就绪，请先完成一次配对。")
                case .unsupported: EmptyView()
                }
            }
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(CardStyle())
    }

    private var preparation: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("本机准备", systemImage: "iphone.gen3").font(.headline)
            LabeledContent("开发者镜像", value: recovery.image.map { "已校验 · \($0)" } ?? "未就绪")
                .accessibilityIdentifier("recoveryImage")
            LabeledContent("配对记录", value: recovery.saved ? "已保存" : "未配对")
                .accessibilityIdentifier("recoveryPair")
            Text("配对时请允许本地网络。切到系统设置后，助手会短暂播放静音音频保持连接，最长 5 分钟。记录只存入本机钥匙串。")
                .font(.footnote).foregroundStyle(.secondary)
            if recovery.saved {
                HStack {
                    Button("重新配对") { showRepair = true }.disabled(!recovery.supported)
                    Spacer()
                    Button("移除记录", role: .destructive) { showForget = true }
                }
            } else {
                Button { recovery.begin(.pair, run: run) } label: {
                    Label("开始本机配对", systemImage: "link")
                }
                .disabled(!recovery.supported)
                .accessibilityIdentifier("beginLocalPairing")
            }
        }
        .disabled(blocked)
        .font(.subheadline).modifier(CardStyle())
    }

    private var connection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("本地回环", systemImage: "arrow.triangle.2.circlepath").font(.headline)
            Text("让助手连回这台 iPhone。选择一种即可，助手不会修改你的 VPN。")
                .font(.footnote).foregroundStyle(.secondary)
            Picker("连接方式", selection: $rocket) {
                Text("LocalDevVPN").tag(false)
                Text("Shadowrocket").tag(true)
            }.pickerStyle(.segmented).accessibilityIdentifier("loopbackProvider")
            if rocket {
                Text("在 Shadowrocket 的「设置 → 其他 → 包含路由」添加以下地址，然后重新连接。")
                Text(verbatim: "10.7.0.1/32")
                    .font(.body.monospaced()).textSelection(.enabled).accessibilityIdentifier("loopbackRoute")
                Button("打开 Shadowrocket") { open("shadowrocket://") }
            } else {
                Text("打开 LocalDevVPN，点 Connect 并允许系统请求。开启时可能断开正在使用的其他 VPN。")
                Link("在 App Store 查看 LocalDevVPN", destination: URL(string: "https://apps.apple.com/app/id6755608044")!)
            }
            Divider()
            Button { recovery.begin(.test, run: run) } label: {
                Label("测试本机连接", systemImage: recovery.tested ? "checkmark.circle.fill" : "antenna.radiowaves.left.and.right")
            }
            .disabled(!recovery.saved || !recovery.supported)
            .accessibilityIdentifier("testLocalConnection")
            Text("配对后可测试回环是否真的连到了本机。测试不会挂载镜像。")
                .font(.footnote).foregroundStyle(.secondary)
            if settingsFailed { Text("无法直接打开，请手动打开对应的 App。").foregroundStyle(.orange) }
        }
        .disabled(blocked)
        .font(.subheadline).modifier(CardStyle())
    }

    private var files: some View {
        DisclosureGroup("手动导入镜像") {
            VStack(alignment: .leading, spacing: 10) {
                Text("已校验的镜像可以重复使用。需要替换时，请从「文件」选择 Xcode 的 iOS_DDI/Restore 文件夹，版本须为 \((try? DeveloperImage.bundled().build) ?? "配套版本")。")
                    .foregroundStyle(.secondary)
                Button("选择 Restore 文件夹") { showFiles = true }.accessibilityIdentifier("importDeveloperImage")
            }.padding(.top, 8)
        }
        .disabled(blocked)
        .font(.subheadline).modifier(CardStyle())
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                ProgressView().tint(.jade)
                Text(recovery.phase.title).font(.headline)
            }
            Text("请保持手机解锁，留在助手页面。").font(.subheadline).foregroundStyle(.secondary)
            if recovery.canCancel { cancel }
        }.frame(maxWidth: .infinity, alignment: .leading).modifier(CardStyle())
    }

    private var pairing: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                ProgressView().tint(.jade)
                Text(recovery.phase.title).font(.headline)
            }
            if scenePhase == .active, let pin = recovery.pin {
                Text(verbatim: pin).font(.largeTitle.monospacedDigit().bold()).privacySensitive()
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                    .background(Color.jade.opacity(0.09), in: RoundedRectangle(cornerRadius: 14))
            }
            Text("1. 打开「设置 → 隐私与安全性 → 开发者模式」。")
            Text("2. 选择与 BetterGI for iOS 配对。系统可能显示电脑图标，实际运行助手的就是这台 iPhone。")
            Text("3. 切回此页查看配对码，回到系统设置输入。请勿把配对码发给他人。")
            Button("打开系统设置") { open("App-prefs:") }
                .buttonStyle(.borderedProminent)
            if settingsFailed { Text("请手动打开系统设置。").foregroundStyle(.orange) }
            Divider()
            cancel
        }.frame(maxWidth: .infinity, alignment: .leading).modifier(CardStyle())
    }

    private var cancel: some View {
        Button("取消本次操作", role: .cancel) { recovery.cancel() }
            .accessibilityIdentifier("cancelRecovery")
    }

    private func open(_ string: String) {
        settingsFailed = false
        guard let url = URL(string: string) else { return }
        UIApplication.shared.open(url) { opened in if !opened { settingsFailed = true } }
    }
}
