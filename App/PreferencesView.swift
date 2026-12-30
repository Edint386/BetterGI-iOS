import SwiftUI
import TouchCore

struct PreferencesView: View {
    @EnvironmentObject var run: RunController
    @State private var instructions = false
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("客户端", selection: $run.settings.region) {
                        ForEach([Region.china, .chinaCloud, .global, .globalCloud], id: \.self) { region in Text(region.label).tag(region) }
                    }
                    .onChange(of: run.settings.region) { _, _ in run.settings.anchors.removeAll() }
                    Picker("单次时长", selection: $run.settings.seconds) {
                        ForEach([20, 60, 120, 300], id: \.self) { n in Text("\(n) 秒").tag(n) }
                    }
                } header: { Text("游戏") } footer: {
                    Text("请选择实际使用的客户端，当前按中文界面识别。切换客户端会清空手动标记。系统可能提前结束后台任务，iOS 18–25 最多运行 20 秒。")
                }
                Section {
                    NavigationLink { BasicSettingsView() } label: {
                        LabeledContent("常用功能", value: "已开 \(run.settings.basics.enabledTitles.count) 项")
                    }
                    NavigationLink { PickupSettingsView() } label: {
                        LabeledContent("拾取名单", value: "\(run.settings.allowedItems.count) 种")
                    }
                    NavigationLink { StorySettingsView() } label: {
                        LabeledContent("对白选择规则", value: run.settings.choiceEnabled ? run.settings.basics.choiceOrder.name : "手动")
                    }
                    Toggle("使用 Duo 内外屏剧情预设", isOn: $run.settings.innerScreenPreset)
                    Toggle("黑幕点击后继续", isOn: $run.settings.basics.intertitles)
                    Toggle("选择普通对白", isOn: $run.settings.choiceEnabled)
                } header: { Text("识别规则") } footer: {
                    Text("只拾取名称完全匹配的物品。Duo 按眼睛图标判断剧情，选项优先。普通对白无需等待菱形出现。其他比例需用截图标定。出现敏感词或无法核对的选项时停下。")
                }
                Section {
                    Button("使用说明与限制") { instructions = true }
                    Button("清除所有标定", role: .destructive) { confirmDelete = true }
                        .disabled(run.settings.anchors.isEmpty)
                } footer: {
                    Text("在本机保存白名单、偏好和小块灰度图标。导入与运行期间的整张截图不写入磁盘，不上传。控制组件来自 Poki，按 AGPL-3.0-only 提供。")
                }
            }
            .disabled(run.state.running)
            .navigationTitle("设置")
            .sheet(isPresented: $instructions) { HelpView() }
            .confirmationDialog("清除所有标定？", isPresented: $confirmDelete) {
                Button("清除标定", role: .destructive) { run.settings.anchors.removeAll() }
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
                    Text("Duo 的内外屏会按全屏比例自动匹配剧情预设。其他情况请在横屏触控模式下分别截取带拾取提示的大世界、带字幕的剧情。用「标定」导入完整截图，点选稳定的图标。绿色十字是建议落点。")
                    Text("红色或黑色边框、分屏、控制器模式和不同的界面缩放都会干扰识别。改变这些设置后请重新标定。")
                }
                Section("本机控制") {
                    Text("使用开发签名安装。在 iPhone 上打开开发者模式，让 Xcode 准备好设备。iOS 必须允许 UI 自动化。若系统未提供开发者框架，只能使用截图预览。")
                    Text("选择「只观察」，等待本机文字识别加载并按系统提示操作。看到切换提示后再在 15 秒内切换到已进入游戏的横屏画面。确认建议合理后，再单独开启真实点击。")
                    Text("离开游戏、返回助手、锁屏或系统收回后台时间都会停止。无法确认一次触摸时不会重试。")
                }
                Section("常用功能") {
                    Text("在首页打开「常用功能」。宝箱和调查共用大世界标记。快速传送只在手动选好的锚点详情页点击。邮件、纪行和派遣需要自己进入相应页面。")
                    Text("显示方向或面板在截图中变化时，助手会丢弃画面。连续两张新画面稳定后恢复，超过 8 秒会停下。遇到此提示，先保持全屏横向，不要反复切换。")
                }
                Section("边界") {
                    Text("本工具只识别屏幕和点按。手机端不使用桌面 F 键提示。请勿在购买、提交物品等界面运行。第三方自动化可能导致账号处罚。")
                }
            }
            .navigationTitle("使用说明").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("完成") { dismiss() } }
        }
    }
}
