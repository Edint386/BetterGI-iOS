import SwiftUI
import TouchCore

struct BasicSettingsView: View {
    @EnvironmentObject private var run: RunController

    var body: some View {
        Form {
            Section {
                NavigationLink { DailySettingsView() } label: {
                    Label("日常与探索",systemImage:"sun.max")
                }.accessibilityIdentifier("dailySettings")
                FeatureRow(icon:"seal",title:"每日委托奖励",detail:"凯瑟琳菜单优先选择黄色委托领奖行",
                           enabled:$run.settings.tools.dailyReward)
            }
            Section {
                FeatureRow(icon: "shippingbox.fill", title: "自动开宝箱", detail: "普通、精致、珍贵、华丽和奇馈宝箱",
                           enabled: $run.settings.basics.chests)
                FeatureRow(icon: "magnifyingglass", title: "自动调查", detail: "只点名称恰好是“调查”的提示",
                           enabled: $run.settings.basics.investigate)
            } header: {
                Text("大世界")
            } footer: {
                if run.worldPreset {
                    Text("使用云·原神 Duo 大世界预设。确认左上角图标后，按从上到下的顺序处理。调查也可能触发任务。")
                } else if run.worldReady {
                    Text("共用拾取的大世界标记。调查点也可能触发任务，按需启用。")
                } else {
                    Text("宝箱和调查共用拾取的大世界标记。先到「标定」导入该屏幕的截图，点左上角菜单图标并保存。未标记时仅预览。")
                }
            }
            Section {
                FeatureRow(icon: "mappin.and.ellipse", title: "快速传送", detail: "打开地图选点后，核对详情页再点传送",
                           enabled: $run.settings.basics.teleport)
                Toggle("重叠时自动选择传送点", isOn: $run.settings.basics.selectTeleportPoint)
                    .disabled(!run.settings.basics.teleport || !run.settings.cloudWorldAvailable(on: run.screenSize))
                    .accessibilityIdentifier("selectTeleportPoint")
                if run.settings.basics.teleport && run.settings.basics.selectTeleportPoint &&
                    run.settings.cloudWorldAvailable(on: run.screenSize) {
                    DelayPicker("选点前等待", value: $run.settings.basics.timing.waypointMS)
                        .accessibilityIdentifier("waypointDelay")
                    DelayPicker("选点后等待", value: $run.settings.basics.timing.panelMS)
                        .accessibilityIdentifier("panelDelay")
                }
            } header: { Text("地图") } footer: {
                Text("云·原神 Duo 从上向下选择首个可传送目标，跳过任务和标记。默认选点前等 200 毫秒，选点后等 50 毫秒。设为立即仍会复核两帧候选和新的详情页。")
            }
            Section {
                FeatureRow(icon: "envelope", title: "领取邮件附件", detail: "邮件页的“全部领取”",
                           enabled: $run.settings.basics.mail)
                FeatureRow(icon: "gift", title: "领取纪行奖励", detail: "纪行页的一键领取或全部领取",
                           enabled: $run.settings.basics.battlePass)
                FeatureRow(icon: "signpost.right", title: "领取探索派遣", detail: "核对派遣页面后点全部领取",
                           enabled: $run.settings.basics.expeditions)
                Toggle("从凯瑟琳对话进入派遣", isOn: $run.settings.basics.enterExpeditions)
                    .disabled(!run.settings.basics.expeditions)
                    .accessibilityIdentifier("enterExpeditionToggle")
                Toggle("领取后再次派遣", isOn: $run.settings.basics.redispatch)
                    .disabled(!run.settings.basics.expeditions || run.settings.tools.customExpedition)
                    .accessibilityIdentifier("redispatchToggle")
                Toggle("收起领取结果", isOn: $run.settings.basics.dismissRewards)
                    .disabled(!run.settings.basics.hasClaim && !run.settings.tools.claimAll && !run.settings.tools.dailyReward)
                    .accessibilityIdentifier("dismissToggle")
            } header: { Text("当前页领奖") } footer: {
                Text("二者同时出现时先领委托。若已自动收起委托奖励，60 秒内回到凯瑟琳菜单会优先处理派遣。一键再派遣仅在本轮发出派遣领取操作后的 12 秒内生效。")
            }
            Section {
                NavigationLink {
                    StorySettingsView()
                } label: {
                    Label("对白选择规则", systemImage: "text.bubble")
                }.accessibilityIdentifier("storyRules")
                NavigationLink {
                    PickupSettingsView()
                } label: {
                    Label("拾取名单", systemImage: "checklist")
                }
            } footer: {
                Text("新功能默认关闭。先用「只观察」检查识别情况。返回助手可随时修改，切回游戏后生效。")
            }
        }
        .navigationTitle("常用功能")
        .toolbar(.hidden, for: .tabBar)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct DelayPicker: View {
    let title: String
    @Binding var value: Int

    init(_ title: String, value: Binding<Int>) {
        self.title = title
        self._value = value
    }

    var body: some View {
        Picker(title, selection: $value) {
            ForEach([0, 50, 100, 200, 300, 500, 800, 1000, 1500, 2000, 3000, 5000], id: \.self) { ms in
                Text(ms == 0 ? "立即" : "\(ms) 毫秒").tag(ms)
            }
        }
    }
}

struct StorySettingsView: View {
    @EnvironmentObject private var run: RunController

    var body: some View {
        Form {
            Section { NavigationLink("邀约、语音与交付") { StoryToolsView() } }
            Section {
                Toggle("自动推进普通对白", isOn: $run.settings.basics.advanceDialogue)
                    .accessibilityIdentifier("advanceDialogue")
                Toggle("黑幕点击后继续", isOn: $run.settings.basics.intertitles)
                Toggle("选择普通对白", isOn: $run.settings.choiceEnabled)
                    .accessibilityIdentifier("chooseDialogue")
                Picker("选择方式", selection: $run.settings.basics.choiceOrder) {
                    ForEach(ChoiceOrder.allCases, id: \.self) { value in
                        Text(value.name).tag(value)
                    }
                }
                .disabled(!run.settings.choiceEnabled)
                .accessibilityIdentifier("choiceOrder")
                Toggle("优先选择金色选项", isOn: $run.settings.basics.preferHighlighted)
                    .disabled(!run.settings.choiceEnabled || run.settings.basics.choiceOrder == .keywords)
                    .accessibilityIdentifier("goldenChoice")
            } footer: {
                Text("首页「推进剧情」是总开关。关闭普通推进后可以手动看对白，只让助手处理黑幕和选项。金色优先仅限已识别的普通气泡，排在暂停词和优先词之后。多条金色选项时暂停。随机选择会在复核期间保持同一目标。")
            }
            Section {
                DelayPicker("普通对白", value: $run.settings.basics.timing.dialogueMS)
                    .accessibilityIdentifier("dialogueDelay")
                DelayPicker("普通选项", value: $run.settings.basics.timing.choiceMS)
                    .accessibilityIdentifier("choiceDelay")
                DelayPicker("邀约选项", value: $run.settings.basics.timing.hangoutMS)
                    .accessibilityIdentifier("hangoutDelay")
            } header: {
                Text("阅读等待")
            } footer: {
                Text("从首次看清目标开始计时。内容或画面变化会重新确认。立即表示不加额外等待，普通对白仍保留最短 200 毫秒点击间隔。")
            }
            Section {
                WordLink(title: "优先词", prompt: "例如 继续前进", words: $run.settings.basics.preferredWords,
                         help: "按名单从上到下查找，长按右侧把手调整顺序。同一个词命中多个选项时暂停。")
                WordLink(title: "暂停词", prompt: "例如 离开", words: $run.settings.basics.pauseWords,
                         help: "只要任意一行包含暂停词，就暂停整组选项，等你手动选择。")
            } footer: {
                Text("暂停词优先于优先词。普通对话不会点击消费、交付或删除。物品交付只能在单独启用并设置具体物品后执行。")
            }
        }
        .navigationTitle("对白选择规则")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct PickupSettingsView: View {
    @EnvironmentObject private var run: RunController
    private var missing: [String] {
        let names = run.settings.pickupNames.union(run.settings.basics.excludedItems)
        return Layout.standard.commonMaterials.filter { !names.contains($0) }
    }

    var body: some View {
        Form {
            Section {
                Picker("拾取模式",selection:$run.settings.tools.lootMode) {
                    ForEach(LootMode.allCases,id:\.self) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented).accessibilityIdentifier("lootMode")
                if run.settings.tools.lootMode == .batch {
                    Picker("点按高度", selection: $run.settings.tools.pickupHeight) {
                        ForEach(PickupHeight.allCases, id: \.self) { Text($0.title).tag($0) }
                    }.accessibilityIdentifier("pickupHeight")
                    if !run.settings.basics.excludedItems.isEmpty {
                        Text("已设不拾取名单，本轮将按名称逐件处理。")
                            .font(.footnote).foregroundStyle(.orange)
                            .accessibilityIdentifier("batchExcluded")
                    } else if !run.worldPreset {
                        Text("全拾取需要云·原神 Duo 大世界预设。当前画幅使用白名单逐件拾取。")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else if !run.settings.pickupEnabled {
                        Text("还需在首页开启「自动拾取」。").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if run.settings.tools.lootMode == .allow {
                    Toggle("识别白名单易错字",isOn:$run.settings.tools.fuzzyLoot)
                        .accessibilityIdentifier("fuzzyLoot")
                } else {
                    NavigationLink {
                        DropListView(deny:true)
                    } label: {
                        LabeledContent("上游黑名单",value:"\(Settings.betterGIDeny.count) 个")
                    }
                    Toggle("个人白名单优先于上游黑名单",isOn:$run.settings.tools.personalOverrides)
                        .accessibilityIdentifier("personalOverrides")
                }
            } header: { Text("云·原神 Duo") } footer: {
                if run.settings.tools.lootMode == .allow {
                    Text("默认匹配完整物品名。易错字功能仅使用上游 \(Settings.betterGIFuzzy.count) 条规则，每个「〇」匹配一个字，需同时确认物品图标和按钮，仍遵守不拾取名单。")
                } else if run.settings.tools.lootMode == .batch {
                    Text("两行以上的掉落会点最上面一行上方的空白。未收起时改为逐件拾取。混有宝箱、调查或个人排除项时不点上方。全拾取可能拿到未逐件核对的物品，需要筛选时请用白名单。")
                } else {
                    Text("黑名单额外接受已核对图标和按钮的掉落。极速模式可跳过彩色掉落行的文字检查，这时无法比对上游黑名单，可能误拾。有个人排除项时仍读物品名。其他画幅和手动标记保留白名单。")
                }
            }
            Section {
                Toggle("使用 BetterGI 物品名单", isOn: $run.settings.useBetterGIDrops)
                    .accessibilityIdentifier("useBetterGIDrops")
                NavigationLink {
                    DropListView()
                } label: {
                    LabeledContent("生效白名单", value: "\(run.settings.pickupNames.count) 种")
                }
                WordLink(title: "个人白名单", prompt: "输入完整物品名", words: $run.settings.allowedItems,
                         help: "与内置物品名单合并，关闭内置名单后只使用这里的名称。")
                WordLink(title: "不拾取名单", prompt: "输入要排除的完整名称", words: $run.settings.basics.excludedItems,
                         help: "按完整名称排除，优先于白名单、宝箱和调查开关。")
            } footer: {
                Text("内置 \(Settings.betterGIDrops.count) 个物品名，包含圣遗物和矿石。不拾取名单优先。只有另行打开宝箱或调查开关时，才会点这些交互。")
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
    }
}

private struct DropListView: View {
    @EnvironmentObject private var run: RunController
    @State private var search = ""
    var deny = false

    var body: some View {
        let names = (deny ? Settings.betterGIDeny : run.settings.pickupNames).sorted()
        List(names.filter { search.isEmpty || $0.localizedStandardContains(search) }, id: \.self) { name in
            Text(name)
        }
        .searchable(text: $search, prompt: deny ? "搜索上游黑名单" : "搜索生效物品名")
        .navigationTitle(deny ? "上游黑名单" : "生效白名单")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct WordLink: View {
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
