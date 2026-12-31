import PhotosUI
import SwiftUI
import TouchCore

/// Each task is independently opt-in. The game stays paused while this app is in front.
struct DailySettingsView: View {
    @EnvironmentObject private var run: RunController
    var body: some View {
        Form {
            Section {
                FeatureRow(
                    icon: "seal", title: "每日委托奖励", detail: "凯瑟琳菜单中优先选择黄色领奖行",
                    enabled: $run.settings.tools.dailyReward)
                Toggle("通用页面领奖", isOn: $run.settings.tools.claimAll)
                    .accessibilityIdentifier("extraRewards")
                if run.settings.tools.claimAll {
                    WordLink(
                        title: "补充领奖页标题", prompt: "输入完整的免费奖励页标题",
                        words: $run.settings.tools.otherRewardPages,
                        help: "仅添加确定为免费领取的页面。同一行出现多个按钮或识别到消费、自选提示时暂停。")
                    Toggle("收起领取结果", isOn: $run.settings.basics.dismissRewards)
                    NavigationLink {
                        GiftSettingsView()
                    } label: {
                        LabeledContent("礼物图标领奖", value: run.settings.tools.claimGifts ? "已开启" : "关闭")
                    }.accessibilityIdentifier("giftSettings")
                }
                NavigationLink {
                    AutomaticEntryView()
                } label: {
                    Label("邮件、纪行与入口", systemImage: "envelope.open")
                }
                NavigationLink {
                    ExpeditionView()
                } label: {
                    Label("探索派遣与角色", systemImage: "signpost.right")
                }.accessibilityIdentifier("planExpeditions")
            } header: {
                Text("日常领奖")
            } footer: {
                Text("通用领奖只处理已知或你添加的页面。只领免费奖励，不确认付款或自选。每日委托和探索派遣同时可领时，先处理委托。")
            }
            Section {
                NavigationLink {
                    PickupSettingsView()
                } label: {
                    LabeledContent("拾取模式与名单", value: run.settings.tools.lootMode.title)
                }.accessibilityIdentifier("dailyLoot")
                NavigationLink {
                    ExplorationView()
                } label: {
                    Label("调查、交互与靠近宝箱", systemImage: "figure.walk")
                }
                NavigationLink {
                    StoryToolsView()
                } label: {
                    Label("邀约、语音与交付", systemImage: "text.bubble")
                }.accessibilityIdentifier("moreStory")
                NavigationLink {
                    ProvisionView()
                } label: {
                    Label("食物与烹饪", systemImage: "fork.knife")
                }.accessibilityIdentifier("provisions")
                NavigationLink {
                    PotSettingsView()
                } label: {
                    LabeledContent("快速进出尘歌壶", value: run.settings.tools.pot.title)
                }.accessibilityIdentifier("potSettings")
                NavigationLink {
                    FishingSettingsView()
                } label: {
                    LabeledContent("钓鱼辅助", value: run.settings.tools.autoHook ? "上钩提竿" : "关闭")
                }.accessibilityIdentifier("fishingSettings")
            } header: {
                Text("探索与剧情")
            }
            Section {
                Toggle("显示技能冷却", isOn: $run.settings.tools.cooldowns)
                    .accessibilityIdentifier("skillClock")
                NavigationLink {
                    ControlLearningView()
                } label: {
                    LabeledContent("附加图标", value: "\(run.settings.tools.learned.count) 个")
                }
            } header: {
                Text("屏幕辅助")
            } footer: {
                Text("云·原神 Duo 可在实时活动中显示当前角色战技和爆发的剩余时间。需要「持续运行」和系统实时活动权限。只在读到连续有效数字时显示。附加图标用于没有文字的按钮。")
            }
        }
        .navigationTitle("日常与探索")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }
}

private struct GiftSettingsView: View {
    @EnvironmentObject var run: RunController
    var body: some View {
        Form {
            Section {
                Toggle("识别已标记的礼物", isOn: $run.settings.tools.claimGifts)
                    .disabled(!run.settings.giftReady(on: run.screenSize) && !run.settings.tools.claimGifts)
                    .accessibilityIdentifier("giftIcons")
                NavigationLink("学习领取图标") { ControlLearningView(initial: .claimGift) }
                    .disabled(run.state.running)
            } footer: {
                Text("选择完整页面标题，只标记免费奖励页右侧、当前可领取的礼物。标题和画幅都相同时，按从上到下的顺序查找这一列。文字领取按钮优先。")
            }
            let marks = run.settings.tools.learned.filter { $0.role == .claimGift }
            Section {
                if !run.settings.giftReady(on: run.screenSize) {
                    Text("当前画幅尚未标记可用的礼物，只会检查文字按钮。").foregroundStyle(.secondary)
                }
                ForEach(Array(marks.enumerated()), id: \.offset) { _, item in
                    LabeledContent(item.boundPage ?? "未设置", value: String(format: "%.3f", item.aspect))
                }
            } header: {
                Text("页面与画幅")
            } footer: {
                Text("每个位置本轮只点一次，最多 30 次，不滚动页面。出现付费、自选、确认或含义不清的提示时请手动处理。只用模拟页面验证过。")
            }
        }.navigationTitle("礼物图标领奖").navigationBarTitleDisplayMode(.inline)
    }
}

private struct FishingSettingsView: View {
    @EnvironmentObject var run: RunController
    var body: some View {
        let ready = run.settings.fishingReady(on: run.screenSize)
        Form {
            Section {
                Toggle("上钩时自动提竿", isOn: $run.settings.tools.autoHook)
                    .disabled(!ready && !run.settings.tools.autoHook)
                    .accessibilityIdentifier("autoHook")
                LabeledContent("当前画幅", value: ready ? "两个图标已保存" : "需要学习两个图标")
                NavigationLink("学习钓鱼界面和提竿按钮") { ControlLearningView(initial: .fishingHUD) }
                    .disabled(run.state.running)
            } footer: {
                Text("手动选饵、抛竿和控制拉力。两个图标都匹配，并且画面中上部出现上钩提示时，助手才会点击一次提竿。")
            }
            Section {
                Text("1. 在出现上钩提示和提竿按钮时，截取完整横屏画面。")
                Text("2. 进入学习页面，在画面上方点一个钓鱼时独有的固定图标并保存。避开动态文字和通用关闭键。")
                Text("3. 将按钮类型换成「上钩时的提竿按钮」，在同一张图上点右下方按钮并保存。")
            } header: {
                Text("用一张截图标记两次")
            } footer: {
                Text("实验功能。只验证过模拟界面，真实提竿时机和不同屏幕布局仍需核对。")
            }
        }.navigationTitle("钓鱼辅助").navigationBarTitleDisplayMode(.inline)
    }
}

private struct PotSettingsView: View {
    @EnvironmentObject var run: RunController

    var body: some View {
        Form {
            Section {
                Picker("目标方向", selection: $run.settings.tools.pot) {
                    ForEach(PotDirection.allCases, id: \.self) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented).accessibilityIdentifier("potDirection")
                if !run.worldPreset {
                    Text("当前画幅或客户端没有启用云·原神 Duo 大世界预设，实际点按不可用。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            } footer: {
                Text("手动放好尘歌壶，靠近它。助手只点与方向一致的独立交互行，每轮一次。离开和进入不会相互触发。")
            }
            Section {
                Toggle("从背包自动放置", isOn: $run.settings.tools.placePot)
                    .disabled(run.settings.tools.pot == .off)
                    .accessibilityIdentifier("placePot")
                NavigationLink("学习小道具分类和尘歌壶图标") { ControlLearningView(initial: .gadgets) }
            } footer: {
                Text("启用后会在空闲大世界打开一次背包。有些页面仅显示图标，可以学习当前画幅上的位置。只有同时读到「尘歌壶」详情和「放置」才会继续，通用确认框请手动处理。")
            }
            Section("验证范围") {
                Text("实验功能，使用模拟页面验证。请先在「只观察」核对，确认周围安全后再启用。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("快速进出尘歌壶")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct AutomaticEntryView: View {
    @EnvironmentObject var run: RunController
    var body: some View {
        Form {
            Section {
                Toggle("领取邮件附件", isOn: $run.settings.basics.mail)
                Toggle("从派蒙菜单进入邮件", isOn: $run.settings.tools.openMail)
                    .disabled(!run.settings.basics.mail)
            } footer: {
                Text("识别到空闲大世界后打开一次派蒙菜单，核对个人资料区和信封图标。信封未识别时可在「附加图标」中学习。")
            }
            Section {
                Toggle("领取纪行奖励", isOn: $run.settings.basics.battlePass)
                Toggle("从大世界进入纪行", isOn: $run.settings.tools.openPass)
                    .disabled(!run.settings.basics.battlePass)
            } footer: {
                Text("自动入口仅适用于云·原神 Duo 大世界预设，每轮各尝试一次。领取后请手动退出到大世界，再检查下一项。不会开启付费纪行。")
            }
        }.navigationTitle("页面入口").navigationBarTitleDisplayMode(.inline)
    }
}

private struct ExpeditionView: View {
    @EnvironmentObject var run: RunController
    var body: some View {
        Form {
            Section {
                Toggle("领取探索派遣", isOn: $run.settings.basics.expeditions)
                Toggle("凯瑟琳菜单自动进入", isOn: $run.settings.basics.enterExpeditions)
                    .disabled(!run.settings.basics.expeditions)
                Toggle("按上次配置再次派遣", isOn: $run.settings.basics.redispatch)
                    .disabled(!run.settings.basics.expeditions || run.settings.tools.customExpedition)
            }
            Section {
                Toggle("自定义派遣", isOn: $run.settings.tools.customExpedition)
                    .disabled(!run.settings.basics.expeditions)
                    .accessibilityIdentifier("customDispatch")
                Picker("派遣时长", selection: $run.settings.tools.expeditionHours) {
                    ForEach(DailyOptions.durations, id: \.self) { value in Text("\(value) 小时").tag(value) }
                }
                WordLink(
                    title: "优先角色", prompt: "输入角色全名", words: $run.settings.tools.members,
                    help: "每行一个角色，按顺序选可见且没有派遣中提示的角色。同一轮已选过的会跳过。")
            } header: {
                Text("自选角色和时长")
            } footer: {
                Text("自定义会停用一键再派遣。请先选定探索地点，助手在当前页核对时长并选角色。未识别到已配置角色、界面有歧义或时长无法核对时停下。")
            }
        }.navigationTitle("探索派遣").navigationBarTitleDisplayMode(.inline)
    }
}

private struct ExplorationView: View {
    @EnvironmentObject var run: RunController
    var body: some View {
        Form {
            Section {
                Toggle("自动调查", isOn: $run.settings.basics.investigate)
                Toggle("额外交互", isOn: $run.settings.tools.extraInteractions)
                WordLink(
                    title: "交互名称", prompt: "如 调查点、挖掘", words: $run.settings.tools.interactions,
                    help: "按完整名称匹配。允许挖掘、查看、采集、拾取、调查、采摘、搜索、阅读或触摸开头的交互。普通「调查」由独立开关控制。")
            } footer: {
                Text("某些交互会触发剧情。不会自动选商店、消耗、传送和通用确认。")
            }
            Section {
                Toggle("开启宝箱", isOn: $run.settings.basics.chests)
                Toggle("短距离靠近宝箱", isOn: $run.settings.tools.walkToChest)
                    .disabled(!run.settings.basics.chests || run.state.running)
            } footer: {
                Text("仅云·原神 Duo。优先直接开箱。没有交互按钮，且只看到一个前方 1～8 米宝箱标记和摇杆时才短推，每轮最多两次。不判断障碍物或悬崖，请留在安全地面并随时观察。")
            }
        }.navigationTitle("大世界交互").navigationBarTitleDisplayMode(.inline)
    }
}

struct StoryToolsView: View {
    @EnvironmentObject var run: RunController
    private var actor: String { run.settings.tools.actor }
    private var endings: [String] { (DailyOptions.optionRoutes[actor] ?? [:]).keys.sorted() }
    var body: some View {
        Form {
            Section {
                Toggle("推进剧情", isOn: $run.settings.dialogueEnabled)
                Toggle("关闭书页和剧情弹窗", isOn: $run.settings.tools.closePages)
                    .disabled(!run.settings.dialogueEnabled)
                #if canImport(ScreenCaptureKit)
                    if #available(iOS 27, *) {
                        Toggle("等待语音结束", isOn: $run.settings.tools.waitForSpeech)
                            .disabled(!run.settings.dialogueEnabled || run.state.running)
                    }
                #endif
            } footer: {
                Text("仅在近期有剧情且检测到阅读或信息页时关闭。语音等待需 iOS 27 真机，每轮由你在系统选择器授权。只分析系统声音，不使用麦克风、不接收视频输出、不保存或上传音频。检测中断时暂停推进。")
            }
            Section {
                Toggle("按邀约路线选择", isOn: $run.settings.tools.hangout)
                    .disabled(!run.settings.dialogueEnabled).accessibilityIdentifier("hangout")
                Toggle("识别并点击邀约跳过键", isOn: $run.settings.tools.skipHangout)
                    .disabled(!run.settings.tools.hangout)
                Picker("角色 / 章节", selection: $run.settings.tools.actor) {
                    Text("仅用自定义词").tag("")
                    ForEach(DailyOptions.optionRoutes.keys.sorted(), id: \.self) { Text($0).tag($0) }
                }.onChange(of: actor) { _, _ in run.settings.tools.ending = "" }
                if !actor.isEmpty {
                    Picker("目标结局", selection: $run.settings.tools.ending) {
                        Text("请选择").tag("")
                        ForEach(endings, id: \.self) { Text($0).tag($0) }
                    }
                }
                WordLink(
                    title: "额外路线关键词", prompt: "输入选项中的特征短语", words: $run.settings.tools.routeWords,
                    help: "每条至少两个字。与目标结局的关键词合并，同一画面命中多行时停下。")
                if run.settings.tools.hangout {
                    Text(
                        run.settings.tools.selectedWords.isEmpty
                            ? "尚未选定路线，遇到选项会停下。" : run.settings.tools.selectedWords.joined(separator: " · ")
                    )
                    .font(.footnote).foregroundStyle(.secondary)
                }
            } header: {
                Text("自动邀约")
            } footer: {
                Text("开启后优先使用邀约规则。只在你选定的路线唯一命中时点击可确认的选项，暂停词仍生效。离开邀约后请关闭以恢复普通对白规则。")
            }
            Section {
                WordLink(
                    title: "允许交付的物品", prompt: "请输入物品全名", words: $run.settings.tools.turnInItems,
                    help: "每次只处理一件。名字、放入和交付步骤必须逐个核对，物品会实际消耗。"
                )
                .disabled(run.state.running)
                Toggle("自动交付指定物品", isOn: $run.settings.tools.turnIn)
                    .disabled(
                        run.state.running || (run.settings.tools.turnInItems.isEmpty && !run.settings.tools.turnIn)
                    )
                    .accessibilityIdentifier("turnIn")
            } footer: {
                Text("请先添加物品。默认关闭，开启后会实际交付，不可撤回。数量不是 1/1、存在稀有或自选提示时交给你处理。")
            }
        }.navigationTitle("剧情辅助").navigationBarTitleDisplayMode(.inline)
    }
}

private struct ProvisionView: View {
    @EnvironmentObject var run: RunController
    var body: some View {
        Form {
            Section {
                TextField("食物完整名称", text: $run.settings.tools.food)
                    .textInputAutocapitalization(.never)
                    .accessibilityIdentifier("foodName")
                Stepper(
                    "间隔至少 \(run.settings.tools.foodMinutes) 分钟", value: $run.settings.tools.foodMinutes, in: 1...120)
                Toggle("自动使用指定食物", isOn: $run.settings.tools.autoFood)
                    .disabled(run.settings.tools.foodName.count < 2 && !run.settings.tools.autoFood)
                    .accessibilityIdentifier("eat")
                Toggle("本轮尝试打开背包", isOn: $run.settings.tools.openBag)
                    .disabled(!run.settings.tools.autoFood)
            } header: {
                Text("食物与增益")
            } footer: {
                Text("使用会消耗食物。间隔跨任务保留，只记上次点击时间。自动开包每轮只尝试一次。可以手动进入背包食物页。只会在物品名称匹配时点使用，不确认复活、批量用量或角色选择。")
            }.disabled(run.state.running)
            Section {
                Toggle("手动烹饪火候辅助", isOn: $run.settings.tools.cook)
                    .accessibilityIdentifier("cook")
            } footer: {
                Text("手动选菜并开始烹饪。检测到金色火候区被指针覆盖时点停止。不会自动选材料、开始下一锅或确认批量烹饪。画面延迟可能影响品质。")
            }
            Section {
                NavigationLink("学习食物、营养袋或停止键图标") { ControlLearningView() }
            }
            Section {
                Toggle("红血时使用便携营养袋", isOn: $run.settings.tools.lowHealth)
                    .disabled(
                        !run.settings.tools.lowHealth && !run.settings.tools.learned.contains { $0.role == .recovery }
                    )
                    .accessibilityIdentifier("lowHealth")
                Stepper(
                    "间隔至少 \(run.settings.tools.recoverySeconds) 秒",
                    value: $run.settings.tools.recoverySeconds, in: 10...120, step: 5)
            } header: {
                Text("大世界回血")
            } footer: {
                Text("仅云·原神 Duo。请在上方学习当前画幅的营养袋回血图标，不要标记复活图标。血条为红色、生命值在 30% 以内且图标匹配才会点按。会消耗食物，与背包共用上次使用时间。")
            }.disabled(run.state.running)
        }
        .navigationTitle("食物与烹饪").navigationBarTitleDisplayMode(.inline)
    }
}

private struct ControlLearningView: View {
    @EnvironmentObject var run: RunController
    @State private var role: ControlRole
    init(initial: ControlRole = .mail) { _role = State(initialValue: initial) }
    @State private var page = ""
    @State private var photo: PhotosPickerItem?
    @State private var screenshot: CGImage?
    @State private var point: CGPoint?
    @State private var message: String?
    var body: some View {
        Form {
            Section {
                Picker("按钮", selection: $role) {
                    ForEach(ControlRole.allCases, id: \.self) { Text($0.title).tag($0) }
                }.onChange(of: role) { _, _ in
                    point = nil
                    message = nil
                }
                if role == .claimGift {
                    Picker("奖励页完整标题",selection:$page) {
                        Text("请选择").tag("")
                        ForEach(run.settings.tools.giftPages,id:\.self) { name in Text(name).tag(name) }
                    }.onChange(of: page) { _, _ in point = nil; message = nil }
                }
                PhotosPicker("选择一张完整横屏截图", selection: $photo, matching: .images)
                    .task(id: photo) {
                        guard let photo else { return }
                        point = nil
                        message = nil
                        screenshot = nil
                        do {
                            guard let data = try await photo.loadTransferable(type: Data.self) else {
                                throw TouchError.invalidImage
                            }
                            let image = try Detector.decode(data)
                            guard image.width > image.height else { throw TouchError.portrait }
                            if !Task.isCancelled { screenshot = image }
                        } catch { if !Task.isCancelled { message = error.localizedDescription } }
                    }
                if let image = screenshot {
                    Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: .fit)
                        .overlay {
                            GeometryReader { g in
                                let box = role.region.scaled(to: g.size)
                                Rectangle().stroke(.orange, style: StrokeStyle(lineWidth: 1, dash: [4, 2]))
                                    .frame(width: box.width, height: box.height).position(box.middle)
                                if let point {
                                    Circle().stroke(.white, lineWidth: 2).frame(width: 16, height: 16)
                                        .background(Circle().fill(Color.jade.opacity(0.5)))
                                        .position(x: point.x * g.size.width, y: point.y * g.size.height)
                                }
                                Color.clear.contentShape(Rectangle()).onTapGesture(coordinateSpace: .local) { tap in
                                    point = CGPoint(x: tap.x / g.size.width, y: tap.y / g.size.height)
                                    message = nil
                                }
                            }
                        }
                    if let point {
                        Button("保存这个图标") {
                            do {
                                let name = role == .foodIcon ? run.settings.tools.foodName : (role == .claimGift ? page : "")
                                if role == .claimGift && !run.settings.tools.giftPages.contains(page) {
                                    message = "请先选择免费奖励页的完整标题。"
                                    return
                                }
                                if role == .foodIcon && name.count < 2 {
                                    message = "请先设置食物全名。"
                                    return
                                }
                                let mark = try ControlMark(role: role, center: point, image: image, item: name)
                                run.settings.tools.save(mark)
                                message = "已保存 · \(role.title)"
                            } catch { message = error.localizedDescription }
                        }
                    }
                }
                if let message { Text(message).font(.footnote) }
            } footer: {
                Text("点橙色范围内的按钮中心。只保留小块灰度特征，完整截图不写入设置。按钮必须和页面特征匹配。营养袋请标记血条左侧的回血图标。")
            }
            if !run.settings.tools.learned.isEmpty {
                Section("已保存") {
                    ForEach(Array(run.settings.tools.learned.enumerated()), id: \.offset) { index, item in
                        LabeledContent(item.boundPage.map { "礼物 · " + $0 } ?? item.role.title,
                                       value: String(format: "%.3f", item.aspect))
                    }.onDelete { run.settings.tools.learned.remove(atOffsets: $0) }
                }
            }
        }.navigationTitle("附加图标").navigationBarTitleDisplayMode(.inline)
            .disabled(run.state.running)
    }
}
