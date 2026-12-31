import SwiftUI
import TouchCore

struct PreferencesView: View {
    @EnvironmentObject var run: RunController
    @EnvironmentObject var keeper: SessionBackground
    @State private var instructions = false
    @State private var recovery = false
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button { run.showSetup = true } label: {
                        HStack {
                            Label("设备准备与后台运行", systemImage: "gearshape.2")
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                        }.contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("deviceSetup")
                    Button { recovery = true } label: {
                        HStack {
                            Label("手机恢复", systemImage: "iphone.gen3")
                                .foregroundStyle(.primary)
                            Spacer()
                            Text("重启后使用").font(.footnote).foregroundStyle(.secondary)
                            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                        }.contentShape(Rectangle())
                    }
                    .disabled(run.state.running || run.access.inProgress || keeper.testing)
                    .accessibilityIdentifier("openRecovery")
                } footer: {
                    Text("后台模式 · \(keeper.summary)  \(run.access == .verified ? "UI 自动化已验证" : "启动时将验证 UI 自动化")")
                }
                Section {
                    Picker("客户端", selection: $run.settings.region) {
                        ForEach([Region.china, .chinaCloud, .global, .globalCloud], id: \.self) { region in Text(region.label).tag(region) }
                    }
                    .onChange(of: run.settings.region) { _, _ in run.settings.clearAnchors() }
                    if run.settings.region == .chinaCloud {
                        Toggle("使用 Duo 内外屏大世界预设", isOn: $run.settings.useCloudWorld)
                            .accessibilityIdentifier("useCloudWorld")
                    }
                    LabeledContent("运行时长", value: "直到手动停止")
                        .accessibilityIdentifier("runDuration")
                } header: { Text("游戏") } footer: {
                    Text("切换客户端会清空手动标记。切出游戏时暂停，回到全屏游戏后自动继续。iOS 可能提前结束后台任务。")
                }
                Section {
                    NavigationLink { BasicSettingsView() } label: {
                        LabeledContent("常用功能", value: "已开 \(run.settings.basics.enabledTitles.count + run.settings.tools.names.count) 项")
                    }
                    NavigationLink { PickupSettingsView() } label: {
                        LabeledContent("拾取名单", value: "\(run.settings.pickupNames.count) 种")
                    }.accessibilityIdentifier("pickupSettings")
                    NavigationLink { StorySettingsView() } label: {
                        LabeledContent("对白选择规则", value: run.settings.choiceEnabled ? run.settings.basics.choiceOrder.name : "手动")
                    }.accessibilityIdentifier("storySettings")
                    Toggle("使用 Duo 内外屏剧情预设", isOn: $run.settings.innerScreenPreset)
                    Toggle("黑幕点击后继续", isOn: $run.settings.basics.intertitles)
                    Toggle("选择普通对白", isOn: $run.settings.choiceEnabled)
                } header: { Text("识别规则") } footer: {
                    Text("拾取默认按白名单完整匹配。云·原神 Duo 还可选黑名单、极速拾取或全拾取。剧情优先检查选项，普通对白无需等待菱形出现。其他比例需用截图标定。遇到敏感词或无法核对的选项时暂停。")
                }
                Section {
                    Button("使用说明与限制") { instructions = true }
                    NavigationLink("关于 BetterGI for iOS") { AboutView() }
                        .accessibilityIdentifier("aboutApp")
                    Button("清除所有标定", role: .destructive) { confirmDelete = true }
                        .disabled(run.settings.anchors.isEmpty && run.settings.tools.learned.isEmpty)
                } footer: {
                    Text("在本机保存白名单、偏好和小块灰度图标。导入与运行期间的整张截图不写入磁盘，不上传。控制组件来自 Poki，按 AGPL-3.0-only 提供。")
                }
            }
            .navigationTitle("设置")
            .sheet(isPresented: $instructions) { HelpView() }
            .sheet(isPresented: $recovery) { RecoveryView() }
            .confirmationDialog("清除所有标定？", isPresented: $confirmDelete) {
                Button("清除标定", role: .destructive) { run.settings.clearAnchors() }
            }
        }
    }

}

struct HelpView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section("先用截图检查") {
                    Text("Duo 内外屏按比例匹配剧情预设。云·原神还有大世界预设，拾取、宝箱和调查共用。自己标记过大世界时优先用匹配当前屏幕的标记。")
                    Text("其他情况可在「标定」导入完整横屏截图，点选稳定图标。不同画幅分别保存。绿色十字是建议落点。")
                    Text("红色或黑色边框、分屏、控制器模式和不同的界面缩放都会干扰识别。改变这些设置后请重新标定。")
                }
                Section("本机控制") {
                    Text("在「设置 → 设备准备与后台运行」验证 UI 自动化。重启后如提示开发者服务不可用，进入「设置 → 手机恢复」。配对码和锁屏密码都只在 iOS 系统界面输入。没有可用框架时仍可预览本地截图。")
                    Text("未选过模式时默认持续运行。本轮使用静音混音，停止时释放。定位仅在主动开启并授权始终允许后用于音频中断。系统管理不用音频或定位，iOS 可能提前结束任务。")
                    Text("选择「只观察」，等待本机文字识别加载并按系统提示操作。看到切换提示后，再切到游戏的全屏横向画面。确认建议合理后，再单独开启真实点击。")
                    Text("控制中心、其它应用或锁屏期间暂停，回到助手可修改设置。返回游戏并核验画面后自动继续。可在首页停止，iOS 收回后台时间或触摸结果不明时也会停止。")
                }
                Section("常用功能") {
                    Text("在「日常与探索 → 拾取模式与名单」选择「全拾取」后，助手会点掉落列表上方的空白处。可用「标定」导入拾取截图查看建议落点，按需调整点按高度。")
                    Text("云·原神 Duo 可从重叠列表选传送点，也可以在凯瑟琳菜单里点黄色「探索派遣」。开启「领取探索派遣」后可单独关闭自动进入。")
                    Text("在首页打开「日常与探索」设置委托、派遣、邀约、食物与烹饪。邮件和纪行默认手动进入，也可单独开启自动入口。学习附加图标后请先用「只观察」核对。")
                    Text("显示方向或面板在截图中变化时，助手会丢弃画面。连续两张新画面稳定后恢复，不限等待时间。遇到此提示，先保持全屏横向，不要反复切换。")
                }
                Section("边界") {
                    Text("默认用屏幕图像判断。等待语音需要单独授权。短推摇杆、交付物品和使用食物分别由独立开关控制，误触可能造成损失。进入购买等敏感页面前请先停止。第三方自动化可能导致账号处罚。")
                }
            }
            .navigationTitle("使用说明").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("完成") { dismiss() } }
        }
    }
}
