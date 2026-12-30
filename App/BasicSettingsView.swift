import SwiftUI
import TouchCore

struct BasicSettingsView: View {
    @EnvironmentObject private var run: RunController

    var body: some View {
        Form {
            Section {
                FeatureRow(icon: "shippingbox.fill", title: "自动开宝箱", detail: "普通、精致、珍贵、华丽和奇馈宝箱",
                           enabled: $run.settings.basics.chests)
                FeatureRow(icon: "magnifyingglass", title: "自动调查", detail: "只点名称恰好是“调查”的提示",
                           enabled: $run.settings.basics.investigate)
            } header: {
                Text("大世界")
            } footer: {
                Text(run.settings.anchors[.world] == nil
                     ? "这两项共用拾取的大世界标记。先在「标定」导入大世界截图，点左上角菜单图标并保存。未标记时只预览。"
                     : "共用大世界标记。调查点也可能触发任务，按需启用。")
            }
            Section {
                FeatureRow(icon: "mappin.and.ellipse", title: "快速传送", detail: "手动选好锚点，助手只点详情页的传送按钮",
                           enabled: $run.settings.basics.teleport)
            } header: { Text("地图") } footer: {
                Text("适用于中文传送锚点和七天神像详情页。不会代选目标或点击重叠点位列表。")
            }
            Section {
                FeatureRow(icon: "envelope", title: "领取邮件附件", detail: "邮件页的“全部领取”",
                           enabled: $run.settings.basics.mail)
                FeatureRow(icon: "gift", title: "领取纪行奖励", detail: "纪行页的一键领取或全部领取",
                           enabled: $run.settings.basics.battlePass)
                FeatureRow(icon: "signpost.right", title: "领取探索派遣", detail: "探索派遣页的全部领取",
                           enabled: $run.settings.basics.expeditions)
                Toggle("领取后再次派遣", isOn: $run.settings.basics.redispatch)
                    .disabled(!run.settings.basics.expeditions)
                    .accessibilityIdentifier("redispatchToggle")
                Toggle("收起领取结果", isOn: $run.settings.basics.dismissRewards)
                    .disabled(!run.settings.basics.hasClaim)
                    .accessibilityIdentifier("dismissToggle")
            } header: { Text("当前页领奖") } footer: {
                Text("先自行进入对应页面。再派遣和收起结果只在本轮确认发出领取操作后的 12 秒内生效。不会点击通用确认、消费、删除或自选奖励按钮。")
            }
            Section {
                NavigationLink {
                    StorySettingsView()
                } label: {
                    Label("对白选择规则", systemImage: "text.bubble")
                }
                NavigationLink {
                    PickupSettingsView()
                } label: {
                    Label("拾取名单", systemImage: "checklist")
                }
            } footer: {
                Text("新功能默认关闭。先用「只观察」检查识别情况。切回助手立即停止。")
            }
        }
        .navigationTitle("常用功能")
        .toolbar(.hidden, for: .tabBar)
        .navigationBarTitleDisplayMode(.inline)
        .disabled(run.state.running)
    }
}

struct StorySettingsView: View {
    @EnvironmentObject private var run: RunController

    var body: some View {
        Form {
            Section {
                Toggle("黑幕点击后继续", isOn: $run.settings.basics.intertitles)
                Toggle("选择普通对白", isOn: $run.settings.choiceEnabled)
                Picker("选择方式", selection: $run.settings.basics.choiceOrder) {
                    ForEach(ChoiceOrder.allCases, id: \.self) { value in
                        Text(value.name).tag(value)
                    }
                }
                .disabled(!run.settings.choiceEnabled)
            } footer: {
                Text("普通对白最短间隔 200 毫秒。黑幕只点底部已匹配的继续提示，纯黑加载页不点。只选唯一选项时，有多条就停下。只选优先词时，没有匹配也会停下。关闭自动选择后仍可推进普通剧情。")
            }
            Section {
                WordLink(title: "优先词", prompt: "例如 继续前进", words: $run.settings.basics.preferredWords,
                         help: "按名单从上到下查找，长按右侧把手调整顺序。同一个词命中多个选项时暂停。")
                WordLink(title: "暂停词", prompt: "例如 离开", words: $run.settings.basics.pauseWords,
                         help: "只要任意一行包含暂停词，就暂停整组选项，等你手动选择。")
            } footer: {
                Text("暂停词优先于优先词。消费、交付、删除等敏感词始终暂停。")
            }
        }
        .navigationTitle("对白选择规则")
        .navigationBarTitleDisplayMode(.inline)
        .disabled(run.state.running)
    }
}

struct PickupSettingsView: View {
    @EnvironmentObject private var run: RunController
    private var missing: [String] {
        Layout.standard.commonMaterials.filter { !run.settings.allowedItems.contains($0) }
    }

    var body: some View {
        Form {
            Section {
                WordLink(title: "拾取白名单", prompt: "输入完整物品名", words: $run.settings.allowedItems,
                         help: "普通物品只拾取名单中的完整名称。宝箱和调查另有独立开关。")
                WordLink(title: "不拾取名单", prompt: "输入要排除的完整名称", words: $run.settings.basics.excludedItems,
                         help: "按完整名称排除，优先于白名单、宝箱和调查开关。")
            } footer: {
                Text("同时出现多件物品时，按画面从上到下选第一件符合规则的物品，点完后重新识别。")
            }
            Section {
                Button(missing.isEmpty ? "常用材料已全部加入" : "追加 \(missing.count) 种常用材料") {
                    let names = missing
                    run.settings.allowedItems.append(contentsOf: names)
                }
                .disabled(missing.isEmpty)
                .accessibilityIdentifier("appendMaterials")
                DisclosureGroup("查看材料名称") {
                    Text(Layout.standard.commonMaterials.joined(separator: "、"))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Button("补回默认物品") {
                    let current = Set(run.settings.allowedItems)
                    run.settings.allowedItems.append(contentsOf: Layout.standard.defaultItems.filter { !current.contains($0) })
                }
            } footer: {
                Text("追加只会加入缺少的名称，不覆盖你设置的名单。具体物品受地区和界面文字影响。")
            }
        }
        .navigationTitle("拾取名单")
        .navigationBarTitleDisplayMode(.inline)
        .disabled(run.state.running)
    }
}

private struct WordLink: View {
    let title: String
    let prompt: String
    @Binding var words: [String]
    let help: String
    @State private var input = ""

    var body: some View {
        NavigationLink {
            List {
                Section {
                    HStack {
                        TextField(prompt, text: $input).submitLabel(.done).onSubmit(add)
                        Button("添加", action: add).disabled(normalized.isEmpty)
                    }
                } footer: { Text(help) }
                ForEach(words, id: \.self) { item in Text(item) }
                    .onDelete { words.remove(atOffsets: $0) }
                    .onMove { words.move(fromOffsets: $0, toOffset: $1) }
            }
            .navigationTitle(title)
            .toolbar { EditButton() }
        } label: {
            LabeledContent(title, value: "\(words.count) 项")
        }
    }

    private var normalized: String {
        input.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCompatibilityMapping
    }

    private func add() {
        guard !normalized.isEmpty else { return }
        if !words.contains(normalized) { words.append(normalized) }
        input = ""
    }
}
