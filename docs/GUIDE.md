# BetterGI for iOS 使用与构建指南

[返回项目首页](../README.md) · [首次准备](#首次准备) · [使用步骤](#使用步骤) · [日常与探索](#日常与探索) · [构建与复核](#构建与复核)

**0.7.0（构建 12） · iPhone 桌面显示「BGI 手机版」**

非官方的 iPhone 触屏辅助项目。使用 SwiftUI、Vision 和 Poki 的本机控制组件，目标为 iOS 18 及以上的中文触摸界面。与 BetterGI、Poki、米哈游及 HoYoverse 无官方关联。保留旧版应用标识 `com.edint.BetterGITouch` 和本地设置，支持同签名覆盖升级。

[本版验证](VERIFICATION.md) · [手机恢复](screens/050-recovery.png) · [回环设置](screens/050-loopback.png) · [直接验证](screens/050-direct.png) · [后台模式](VERIFICATION-0.4.0.md) · [云游戏与拾取验证](VERIFICATION-0.3.0.md)

[日常与探索入口](screens/060-daily.png) · [黑名单](screens/060-deny.png) · [极速拾取](screens/060-loot.png) · [邀约](screens/060-hangout.png) · [食物与烹饪](screens/060-food.png)

[阅读等待](screens/070-story.png) · [尘歌壶](screens/070-pot.png) · [提竿标记](screens/070-hook.png) · [绑定领奖页](screens/070-gift.png)

## 首次准备

首次安装或从 0.3.0 升级后会显示引导。已走完引导的 0.4.0 用户可以从「设置 → 手机恢复」提前配对。在「设置 → 设备准备与后台运行」可以随时重开引导。请先停止本轮，再验证权限或更换后台方式。

1. **开发者模式**。在 iPhone「设置 → 隐私与安全性 → 开发者模式」启用并按提示重启、确认。看不到入口时可在 Mac 的 Xcode 设备窗口完成信任和设备准备。助手不能替你更改系统开关。
2. **UI 自动化**。查看「设置 → 开发者 → 启用 UI 自动化」。如果系统没有显示这项，可直接回助手点「验证 UI 自动化」。仅在 iOS 自己的界面输入锁屏密码。验证会建立临时会话并检查系统界面可读性，随后关闭，不保存截图或发送触摸。未通过时可以先预览截图。重新启动任务仍会实测权限。
3. **后台运行**。尚未选择过模式时，默认使用「持续运行」。只有手动开始本轮任务后才会在后台播放静音音频，与游戏声音混播，可能增加耗电。停止时释放。可以先点「测试静音音频」做一秒前台试播。明确选过「系统管理」的用户会保留这一选择，iOS 可以提前收回系统分配的后台时间。可选的定位辅助仍默认关闭。
4. **定位辅助可选**。打开开关后点「申请使用期间定位」，确认后再点「申请始终允许」。若 iOS 不再弹窗，使用「打开 App 设置」调整。仅在明确开启、已获得始终授权且本轮音频不可用时请求更新，音频恢复或任务停止后释放。不需要精确位置，不查看、保存或上传坐标。允许系统显示定位指示。
5. **实时活动和后台刷新**。持续运行时会尝试在锁屏和灵动岛显示本轮状态，可用「停止」结束当前任务。可在本 App 的系统设置核对实时活动，在「设置 → 通用 → 后台 App 刷新」查看刷新状态。后台刷新时间由系统决定，低电量模式会影响可用性。

## 手机重启后怎样恢复

识别和点击都在 iPhone 上运行。开发者镜像是一套 iOS 开发工具，挂载后本次开机通常可以一直使用。**显示「开发者框架可用」时，直接验证 UI 自动化即可，无需电脑或回环。** 首次安装、开发者模式、签名有效期和每次开机的开发者服务是不同的事情。App 不会随重启自动启动游戏任务。

| 时候 | 操作 |
| --- | --- |
| 提前准备，iOS 27 及以上真机 | 连上 Wi-Fi，进入助手「设置 → 手机恢复」，核对「开发者镜像」已校验，点「开始本机配对」，允许本地网络。 |
| 首次配对 | 去 iPhone「设置 → 隐私与安全性 → 开发者模式」，选择与 BetterGI for iOS 配对。系统可能显示电脑图标，实际是手机里的助手。切回助手查看配对码，再到系统设置输入。最长等 5 分钟，取消或结束后停止广播和临时静音音频。配对码无需发给任何人。 |
| 出门前试一次 | 手动开启一种本地回环，回助手点「测试本机连接」。它会验证本机配对及开发者服务，既不挂载镜像，也不点击屏幕。 |
| 重启后开发者框架不可用 | 解锁手机，连 Wi-Fi 和互联网，开启同一种回环。在助手「设置 → 手机恢复」点「恢复并验证 UI 自动化」。保持助手在前台，按系统提示完成授权。确认「UI 自动化已验证」后可关闭回环，手动启动任务。 |

回环只用于让助手连接到这台 iPhone 自己。任选一种即可。

- [LocalDevVPN](https://apps.apple.com/app/id6755608044) 打开后点 Connect，按 iOS 提示确认。它可能会断开其他 VPN。
- Shadowrocket 在「设置 → 其他 → 包含路由」添加 `10.7.0.1/32`，重新连接。仅安装 App 或开启普通代理不能证明本机回环可用。

本机恢复使用 [Poki 的配对流程](https://github.com/JosssphZhou/poki/blob/4c3b0142964e7cf15f2a33d5f116831b3b387bfc/native/launcher/src/pair.rs) 和 [idevice](https://github.com/jkcoxson/idevice/tree/89702099f4d7552f704f93b4526756abda319ceb)。只有用户点按才会发起配对或连接。配对服务只接受本机来源，关闭页面即结束。配对记录只保存在本机解锁后可读、不可迁移的钥匙串项目中。要撤回信任，在系统开发者模式中解除配对，并在助手移除记录。恢复挂载时通过 HTTPS 向 Apple 申请个性化验证，会提交必要的设备和镜像参数。不会上传游戏画面和配对记录。

当前本机恢复仅支持 iOS 27 及以上真机和经过校验的 Xcode 27C47 Cryptex 镜像。不能保证所有系统版本都接受这份镜像。只用蜂窝网络、镜像失效、系统接口变化或服务未开放时，可连接 Mac 用 Xcode 重新准备。iOS 18 至 26 仍可使用已经准备好的开发者服务。手机恢复功能不能续签证书。

## 使用步骤

1. 首先在「设置」匹配实际客户端。国服、云·原神、国际服和国际云版使用各自的应用标识，当前规则按中文界面识别。
2. **只跑剧情**时打开「推进剧情」和「使用 Duo 内外屏剧情预设」，可以关掉拾取。剧情默认包含黑幕旁白。要自动点右侧的对白气泡，在「常用功能 → 对白选择规则」打开「选择普通对白」。如果只想处理单个气泡，选择「只选唯一选项」。关闭此开关仍可推进无分支的普通剧情。
3. 在「常用功能」里分别打开宝箱、调查、快速传送或奖励功能。快速传送开启时，云·原神 Duo 默认自动选择重叠列表中的首个可传送点。需要自己选时，关闭「重叠时自动选择传送点」。
4. **国服云·原神 + Duo** 开启「使用 Duo 内外屏大世界预设」后，拾取、调查和开箱不需要手动标定。已有同画幅大世界手动标记时优先使用它。其它客户端或画幅可在「标定」导入完整横屏截图，点左上角固定菜单图标并保存，避开小地图。手动标记按画幅分别保存，切换客户端会清空手动标记。
5. 先用「只观察」核对识别结果。等助手加载文字识别并按系统提示授权后，再切换到全屏横向的游戏。切到其他应用、显示区域变化或锁屏会暂停点按。回到助手可改参数，返回游戏后会重新核验画面。
6. 需要自动点击时，先停止观察，再选「开始点击」并确认。运行期间可随时回助手调整功能、名单和标定。「停止运行」结束本次会话。iOS 可能收回后台时间，系统权限失效或触摸结果不明时也会结束。第三方自动化可能误触或导致账号处罚。

## 想自己看剧情，只自动选对白

首页打开「推进剧情」总开关。在「设置 → 对白选择规则」关闭「自动推进普通对白」，开启「选择普通对白」。黑幕是否点继续可以单独决定。只想免去反复点击时，保留普通推进并关闭自动选择。

- 「阅读等待」可以分别给普通对白、普通选项和邀约选项设置 0 到 5 秒的额外等待。计时从首次识别目标的画面开始，修改设置、画面中断或换了一组选项都需要重新确认。设为「立即」仍保留原有点击间隔和画面复核。
- 暂停词和敏感提示始终优先。启用邀约时只走选定的路线。普通选项先查优先词，再查可选的金色优先，最后才使用最上方、最下方或随机选择。随机选择在同一轮复核中保持不变。
- 「只选唯一选项」遇到多行仍暂停。「只选优先词」未命中时也会暂停。金色优先只处理带普通气泡的清晰文字，多条金色候选时请手动选择。它不代替凯瑟琳的专用菜单规则。

## 点列表上方全拾取

[查看全拾取设置页](screens/061-pickup.png) · [查看双行掉落和补拾验证](VERIFICATION.md)

1. 在首页开启「自动拾取」，进入「日常与探索 → 拾取模式与名单」选择「全拾取」。已有的白名单、黑名单、极速拾取设置不会自动切换。仅在国服云·原神 Duo 内外屏预设下启用，其他画幅或大世界手动标记会回到白名单逐件拾取。
2. 靠近多件掉落时，助手根据第一行和最后一行的距离计算行距，点击首行文字中心上方约四分之三行的位置。两行及以上才尝试。默认「标准」，也可在「点按高度」改为「靠近首行」或「再高一点」。可在「标定」导入整张横屏截图查看绿色十字，无需保存手动标记。
3. 同一批物品最多点一次上方。如果提示仍在，等待至少 450 毫秒后逐件补拾。列表真正消失且重新确认两帧大世界画面后才允许下一次全拾取。

全拾取会请求游戏拿走整批物品，不能保证逐个筛选。发现调查、宝箱、模糊的交互行、行距不一致或已有个人不拾取项时，助手放弃上方点击，按原有逐行规则和开关处理。只想拿特定材料时请选白名单。

## 日常与探索

从首页打开「日常与探索」。旧设置沿用原值。新功能默认关闭，拾取继续使用白名单。优先在「只观察」核对当前画幅。需要前一步实际触摸成功的后续动作，在预览里不会自动出现。

| 功能 | 开启前要做的事 | 执行条件和限制 |
|---|---|---|
| 每日委托奖励 | 与凯瑟琳对话 | 只点黄色委托领奖行。与派遣都能处理时先领委托，不点冒险等阶奖励。若本轮已自动收起委托奖励，60 秒内回到同一菜单时可以继续处理派遣 |
| 探索派遣 | 选择按上次配置，或指定角色优先顺序与 4、8、12、20 小时之一 | 自定义模式需要先选地点。跳过同一行标记为派遣中的角色，核对本轮选择的角色和时长后派出 |
| 通用页面领奖 | 打开免费奖励页。可自行补充页面的完整标题 | 先核实页面与按钮。有付费、自选、兑换或确认等提示时暂停 |
| 邮件、纪行 | 开启对应领取项后，可分别启用自动入口 | 每轮从空闲大世界各尝试进入一次。邮件还要识别派蒙菜单和信封。领取后手动退回大世界 |
| 黑名单、极速拾取 | 在「拾取模式与名单」中选择 | 黑名单根据物品行、名称和排除规则判断。极速模式在没有个人排除项时也会直接处理部分带彩色名称和图标的掉落，无法比对这些行的文字黑名单，存在误拾风险 |
| 额外交互 | 填写完整的交互提示 | 只处理已允许的交互动词和名称，可能会触发剧情。单独的「调查」由原开关控制 |
| 短距离靠近宝箱 | 开启自动开箱和短距离靠近，保持前方安全 | 当交互行还未出现且确认唯一前方宝箱、1 至 8 米距离和摇杆时短推。本轮最多两次，无法绕障或判断悬崖 |
| 剧情书页与弹窗 | 开启推进剧情和关闭书页 | 近期有对白，且已识别信息页标题和关闭控件时才关闭 |
| 物品交付 | 明确添加允许交付的物品全名 | 选择、放入、交付分别核对。最后要求同名和 1/1。交付会消耗物品，遇到稀有、多选和数量不符时暂停 |
| 自动邀约 | 选择角色、结局或输入关键词 | [上游邀约资料](https://github.com/babalae/better-genshin-impact/tree/68f4c8d51e4898b8a9ebb5a6f0c33b7ea49dcac4/BetterGenshinImpact/GameTask/AutoSkip/Assets)含 19 组、102 条结局。根据两侧图标和文字选择唯一命中项，可单独开启跳过。普通对白也受路线限制，离开邀约后记得关闭 |
| 等待语音结束 | iOS 27 真机，每轮在系统选择器内单独授权 | 仅接收系统声音输出，近期有对白时用本机 SoundAnalysis 判断说话声。没有新的音频结果时暂停推进。未请求麦克风，不保存或上传音频。背景人声可能影响判断 |
| 食物与增益 | 输入食物完整名称并指定间隔，可选本轮自动打开背包 | 在食物详情核对名称后点击使用。复活、选择角色、数量确认等由用户处理。跨会话保留上次点击时间 |
| 便携营养袋 | 先用当前屏幕的截图学习血条左侧的回血图标，再单独开启 | 需要红色血条和生命值数字相符，且生命值大于 0、不超过 30%。有最短使用间隔，可能消耗食物。不要标记复活图标 |
| 烹饪火候 | 手动选择菜品、材料并开始手动烹饪 | 需要稳定的金色区域、白色指针和停止按钮。指针遮住火候区时点停止，延迟可能影响品质 |
| 技能冷却 | 开启持续运行和系统实时活动 | 从当前角色的战技、爆发按钮读数，连续两次相符才显示倒计时。没有读到数字时不显示，不推断全队冷却 |

大世界自动入口、短推、营养袋、黑名单、极速拾取、全拾取及冷却显示依赖国服云·原神 Duo 大世界预设。附加图标只保存局部灰度值、相对位置、画幅以及对应的物品名或页面标题。切换客户端或清除所有标定会删除已学习的图标。调整食物、交付名单、短推、语音等待及附加图标前请先停止本轮。真实游戏对话、材料和食物可能不可撤回。

## 实验功能

以下功能均从「日常与探索」进入，默认关闭。现阶段使用模拟页面和已有云原神画面测试，真实控件样式及触摸反馈仍待验证。请先使用「只观察」。需要上一步实际触摸回执的流程，在观察模式下只会给出第一步建议。

### 快速进出尘歌壶

1. 在国服云·原神 Duo 大世界预设下选择「进入」或「离开」。若自己已经放好了壶，靠近壶即可。助手要求右侧图标、按钮边界以及与指定方向一致的完整交互文字同时成立。
2. 可选「从背包自动放置」。助手从空闲大世界打开一次背包，再查找小道具和尘歌壶。如果格子没有文字，可在「附加图标」分别学习分类和壶的图标。整理背包后如图标移位，需要重新标记。
3. 只有详情标题为「尘歌壶」且右下方有唯一「放置」按钮才会放置。通用确认框、邀请和多人页面交给你处理。放置后还要等大世界的新交互行。每轮只尝试进出一次，切换方向不会立刻反向操作。

### 钓鱼辅助

先手动选饵和抛竿，截取一张出现上钩提示和提竿按钮的完整横屏画面。在「钓鱼辅助 → 学习钓鱼界面和提竿按钮」先标记上方钓鱼界面独有的固定图标、保存，再切换按钮类型，标记同一张图上右下方的提竿键。固定标记应在等待和上钩时都可见。不要选择通用关闭按钮。

两个标记都匹配当前画幅后，才可打开「上钩时自动提竿」。助手还会核对屏幕中上方完整的中文上钩提示和连续两次新画面。超过 850 毫秒的动作帧作废。同一提示只点一次，重新提竿需要至少两帧确认当前钓鱼界面已回到等待状态，且距离上次提竿至少 3 秒。控拉力、取鱼和下一次抛竿由你操作。

### 礼物图标领奖

开启「通用页面领奖」，进入「礼物图标领奖 → 学习领取图标」。选择完整的免费奖励页标题，在对应画幅的横屏截图中标记右侧可领取的礼物中心，再打开「识别已标记的礼物」。没有对应标题时，先在通用领奖里补充页面名称。

文字领取按钮优先。找不到文字按钮时，助手仅在该标题和画幅下检查已学习的一列，从上到下逐个复核。出现购买、确认、需要自选等提示时暂停。不会滚动，每个位置每轮只点一次，每轮最多 30 个图标。已领取和未领取图标过于相似时不要启用。

## 如何判断与点击

| 功能 | 触发条件 | 处理方式 |
|---|---|---|
| 普通对白 | Duo 左上角眼睛、字幕首批笔画可见且没有分支 | 首帧即可推进，最短间隔 200 ms，不等待底部菱形或整句 OCR |
| 黑幕旁白 | 中间三分之一主要为黑色、有中央亮字，且底部有“点击后继续”字形 | 点继续文字，黑幕之间至少 1.2 秒。纯黑和加载页不点 |
| 对白选项 | 识别到气泡与清晰文字，开启「选择普通对白」 | 最上方、最下方、随机、只选唯一项或只选优先词。暂停词、敏感词和歧义优先阻止操作 |
| 默认拾取 | 大世界标记、物品图标、完整名称命中生效白名单 | 只点画面右侧的可拾取行，按从上到下的顺序逐件复查。排除名单优先。 |
| 开启宝箱、调查 | 两个独立开关，共用大世界标记 | 云·原神 Duo 校验左上角控件、对应的行图标和文字。遇到“调查机关”等更长的提示会跳过。 |
| 快速传送 | 已打开大地图，明确的传送候选或详情按钮 | 云·原神 Duo 支持重叠列表，先识别图标和文字选择首个有效目标，再读新画面核对“传送”。其它画幅保留手动选点后的详情页确认。 |
| 邮件和纪行 | 进入相应页面，核对标题和下方“全部领取”或“一键领取” | 只点已识别的按钮，不删除邮件、不付费、不代选奖励 |
| 凯瑟琳菜单 | 云·原神 Duo，开启「领取探索派遣」及「从凯瑟琳对话进入派遣」 | 对话眼睛、凯瑟琳姓名、派遣图标及完整的黄色“探索派遣”同时出现时，核对两帧后点该行。独立于普通对白开关。委托领奖有独立开关 |
| 派遣页面 | 左上角有“探索派遣”，左下有“全部领取”或“一键领取” | 可选“领取后再次派遣”。打开菜单不算已经领取。指定角色模式与一键再派遣互斥 |
| 收起领取结果 | 本轮已经发出领取操作，检测到奖励标题和明确的空白继续提示 | 领取后 12 秒内有效。再派遣同样需要本轮已确认的派遣领取记录 |

在云·原神 Duo 预设下，调查、普通宝箱和部分掉落可用图标与完整字形在首帧确认。其余白名单物品只有在 OCR 高置信匹配、物品图标区域有笔画且检测到按钮上下边线时才可首帧处理。排除项优先。手动标定、证据较弱的物品、对话选项和领奖流程保留两帧确认。

手动标定后先检查你的大世界标记。若仍开启云原神预设且两个大世界控件也匹配，沿用云原神的行图标。其他布局按实际文字行检查。物品图标与文字被读成一串时，只有画面中确实存在间隙且复读结果完整一致，才采用单独的物品名。宝箱末字漏读或错读时，助手用同一行的完整字形逐字核对，不会直接将相似词替换为宝箱。

地图刻度、锚点标题、定位图标和「传送」字形全部核实后，详情可首帧响应。云原神 Duo 开启自动选点后，可在「常用功能 → 地图」调整选点前与选点后等待。默认值分别为 200 和 50 毫秒。前者要求同一目标持续出现，后者从选点的触摸回执开始计时。两项设为「立即」也需要两帧候选和新的详情画面。

切到别的 App 时暂停读屏和点按。回助手可改设置，返回游戏会重新检查显示区域，跨屏或中断后连续两张新画面几何一致才恢复。过期帧不点，触摸回执不明确时不重发。若系统文字识别暂时出错，丢弃该帧和未确认的候选，后续重新识别。

### 灵动岛提示「任务失败」

这是 iOS 的后台任务状态，与游戏内一次识别失败是两回事。「系统管理」模式可能因系统收回时间而结束。持续运行模式下若静音音频无法启动且没有可用的定位辅助，也可能回退到系统管理。应用内停止、实时活动停止和系统面板取消均按正常结束处理。真正的自动化失效、后台时间耗尽和触摸结果不明会分别显示。进程被直接终止时只能确定上次没有正常结束。

### 排查识别和点按延迟

回到助手后，在首页「本轮记录 → [耗时明细](screens/062-timings.png)」查看最近 8 次建议或操作。列表按发生时间倒序排列，开启下一轮会清空。只记录操作类别、计数和耗时，不保存本轮游戏截图、文字、位置或音频。

- **读屏**包含本帧的前台、锁屏检查和获取画面。切换应用、控制中心和折叠屏切换期间会暂停，回到游戏后重新确认。
- **识别**包含图像解码、图标匹配和必要的文字识别。显示「复用」表示游戏画面字节和识别条件都与上一次相同。
- **校验与派发**包含触摸前的复核和等待系统触摸回执。只观察时不发出操作，因而没有这一段。

这里的总时间只覆盖产生建议或发出操作的那一帧。多帧确认、动画等待、云游戏串流和服务器响应都会影响实际体感。全拾取后会等 450 毫秒再获取新图，避免读取尚未收起的列表。

### 拾取名单与上游对应关系

从 [BetterGI 1.0.33 资源包的默认名单](https://github.com/babalae/bettergi-libraries/blob/1cfb40f052134a0f0ac6b7261dcdb7e2d52c2388/BetterGI.Assets.Other/Assets/Config/Pick/default_pick_white_lists.json) 中筛出 676 个普通物品名称。与原来 19 项个人名单合并、去重后默认 678 项。使用原默认名单的用户升级后自动启用，原来已自定义的名单保持原范围。在「设置 → 拾取名单」查看、搜索、关闭内置名单，或把个别物品加入不拾取名单。触屏版直接定位目标行，无需用鼠标滚轮切换。可选「识别白名单易错字」。只有已确认物品图标和按钮且名称在最终名单里，才按上游 27 条规则匹配。每个「〇」严格匹配一个字，匹配到多个名称时暂停。个人不拾取项同时约束原始和纠正后的名称。

黑名单按[上游默认名单](https://github.com/babalae/bettergi-libraries/tree/1cfb40f052134a0f0ac6b7261dcdb7e2d52c2388/BetterGI.Assets.Other/Assets/Config/Pick)的 4,924 条记录去重后核对 4,901 个名称，仅在黑名单、极速拾取和全拾取的文字判断中生效。螃蟹、晶核等物品同时出现在上游白名单和黑名单中，各模式独立判断。只有单独打开个人例外时，个人白名单才能放行上游黑名单项。个人不拾取名单与敏感词仍然优先。

[快速传送](https://github.com/babalae/better-genshin-impact/blob/abb0be2b72bcf02e14e561c3ba67a210393ada0a/BetterGenshinImpact/GameTask/QuickTeleport/QuickTeleportTrigger.cs#L154-L202) 按候选行高度排序。触屏版对齐上游 200 ms 候选等待和 50 ms 详情等待，重新读取当前画面，保留触屏的两帧确认。已接入 26 类候选图标，实际验证覆盖“七天神像-冰”列表和“传送锚点”详情，其他类别未逐项实测。

Duo 先用最长边 569 像素的小图做快速判断，只在需要文字时从同一帧取高分辨率内容。普通对白和黑幕不读整句文字。截图预览与实机触控落点按屏幕比例换算。其它比例可在标定页保存剧情和气泡标记。切换客户端后重新核对。首页会显示读屏、识别、触摸回执耗时和被丢弃的过期帧数。

### 右侧只有一个带括号的短选项

例如“（转动花瓶。）”仍按选项处理。0.2.1 先读取完整文字行，读不清时在同一帧复读一次。对于带括号的低分行，复核时避开最右边的括号。两次都有字时要求位置重叠、正文和数字一致，至少有一次置信度达到 0.50。选项之间仍有 1.5 秒间隔，普通对白切到选项无需额外等满 1.5 秒。选择前仍要在两张有效截图上确认，选项看不清时停下，不会改点下方字幕。

## 为什么原来碰到黑幕会停下

直接对照了 [BetterGI 上游的 200 ms 节流](https://github.com/babalae/better-genshin-impact/blob/abb0be2b72bcf02e14e561c3ba67a210393ada0a/BetterGenshinImpact/GameTask/AutoSkip/AutoSkipTrigger.cs#L287-L326)、[对话推进](https://github.com/babalae/better-genshin-impact/blob/abb0be2b72bcf02e14e561c3ba67a210393ada0a/BetterGenshinImpact/GameTask/AutoSkip/AutoSkipTrigger.cs#L390-L445)和[独立黑屏判定](https://github.com/babalae/better-genshin-impact/blob/abb0be2b72bcf02e14e561c3ba67a210393ada0a/BetterGenshinImpact/GameTask/AutoSkip/AutoSkipTrigger.cs#L478-L504)。这是 Windows 源码的触发条件，设备上的截图、后台调度和触摸都要额外耗时。

黑幕中没有左上角眼睛图标。上游在画面中间三分之一统计纯黑像素，50% ≤ 比例 < 98.999% 时才有资格发出鼠标操作。手机端考虑 JPEG 压缩因素，将灰度不超过 12 计为暗色，并且要求中央的白字与底部的继续提示同时成立。不会把纯黑画面、普通加载页或缺少继续提示的暗场当作可点击黑幕。相同目标保留重复次数限制。

[点击后继续的特征](../Core/Resources/Intertitle.json)仅保存 46×12 灰度字形和定位参数。其来源为本机提供的 9432 截图。用户完整图片、UID 和系统通知不随包分发。

## Poki 可行性

核对了 [JosssphZhou/poki](https://github.com/JosssphZhou/poki/tree/4c3b0142964e7cf15f2a33d5f116831b3b387bfc) 的原生控制路径、Swift 包装、iPhone 指南和构建配置。手机应用内无法仅靠 SwiftUI 公开接口点按其他 App。Poki 的本地实现依赖系统开发者框架及用户授权的 UI 自动化会话。它可以取得截图、前台标识、屏幕几何和一次触摸的回执，适合低频的拾取与剧情点击。短时原型具备工程可行性。开发者服务、后台时间与实际游戏响应仍需逐台确认。

- [原生会话](https://github.com/JosssphZhou/poki/blob/4c3b0142964e7cf15f2a33d5f116831b3b387bfc/native/ios-app/Poki/Native/InProcess.h) 的 `prepare` 可能由系统请求授权。助手不会询问或记录密码，不尝试解锁设备。
- [框架加载](https://github.com/JosssphZhou/poki/blob/4c3b0142964e7cf15f2a33d5f116831b3b387bfc/native/ios-app/Poki/Native/RecoveredNative.m) 需要设备上的 Developer Disk Image 可用。请在 iPhone 开启开发者模式，在 Xcode 的设备窗口完成信任和设备准备。若 iOS 提供「开发者 → 启用 UI 自动化」，需要允许。非公开接口可能随 iOS 版本改变。
- [上游 Poki 的会话选择](https://github.com/JosssphZhou/poki/blob/4c3b0142964e7cf15f2a33d5f116831b3b387bfc/native/launcher/src/supervisor.rs) 优先使用已经挂载的镜像。当前实现保持这条直接路径，另为 iOS 27 适配了手机配对、验证和手动恢复。代理配置由用户自行管理。没有内置 VPN，也没有接入远程控制、账号、聊天或续签功能。
- 「系统管理」保留 iOS 26 及以上的 BGContinuedProcessingTask，旧系统和模拟器使用系统短时任务。「持续运行」使用与游戏声音混播的静音音频，监测音频中断、耳机路由变化和媒体服务重置，只有本轮还在运行才会恢复。音频启动失败且无可用定位辅助时，改用系统管理并显示原因。应用不使用麦克风，不修改设备音量。
- 后台刷新只为现有任务提供复核音频的机会。请求的最早时间为 15 分钟以后，并无固定唤醒周期。用户停止、应用被终止或设备重启后，不会自动恢复游戏控制。系统仍可能暂停或结束任务，不能承诺永久后台运行。
- [Poki 对照、真机安装及测试边界](VERIFICATION.md) 记录了两种后台策略、定位条件与实测范围。
- 通过 `PKDisplayGeometry` 把识别点换算成当前横屏逻辑点，Poki 再做物理面板变换。分屏、锁屏、异常方向或几何不一致时不发送触摸。仅针对个人开发测试，不适合作为 App Store 公开发行能力。

## 构建与复核

以下命令均在仓库根目录执行。Swift Package 测试与离线工具可直接在 macOS 上运行。App 完整构建需要 Apple 芯片 Mac、Xcode 27、Rust 稳定版（本版使用 1.101.0）、CMake 和 Git。已保留 Xcode 工程，修改 `project.yml` 后才需重新生成。初次构建联网下载锁定版本的源码和 Cargo 依赖。下列 rustup 命令只需在未安装相应编译目标时执行。

**首次构建**需要 Python 3 和 curl。运行下面第一条命令，从 [BetterGI.Assets.Other 的固定版本](../Vendor/BetterGI/NOTICE.md) 获取三份拾取名单，校验内容并写入本机 `Core/Resources/`。有本地副本时只做校验。离线构建可改用 `python3 Scripts/prepare_pickup_lists.py --source /path/to/Assets/Config/Pick`，使用同一版本的上游原文件。仅需验证现有文件时可传入 `--check`。打包和云原神回放脚本会自动准备名单。

```bash
python3 Scripts/prepare_pickup_lists.py
swift test -j 1
swift run touch-replay /path/to/landscape.png
CHOOSE=1 LIVE_SIZE=1 swift run touch-replay /path/to/dialog-choice.png
LIVE_SIZE=1 swift run touch-replay /path/to/landscape.png
rustup target add aarch64-apple-ios aarch64-apple-ios-sim
bash Scripts/build_recovery.sh iphoneos
bash Scripts/build_recovery.sh iphonesimulator
cargo test --release --locked --manifest-path Vendor/DeviceRecovery/Cargo.toml
xcodegen generate --spec project.yml
bash Scripts/package.sh
```

设备构建脚本只生成 `build/BetterGI-iOS-unsigned.ipa`，不会签名、安装或上传。设备包包括 BetterGILive 实时活动扩展。安装前需按同一团队先签扩展再签主 App，两者各用自己的应用标识。脚本会校验扩展、版本、资源包与许可文件。

### 私人镜像准备

镜像不会随 IPA 或源码分发。可从自己的 Xcode 复制一次，在 App 私有目录中保留，正常覆盖升级时可以复用。清除 App 数据、删除 App 或更换设备可能需要重新导入。请先完成安装，然后选择一种方式。

- 有 Mac 时可运行下方脚本。它只复制已校验的五个文件到指定设备的助手容器，并逐个读回校验，不操作手机配对或游戏。默认源目录是 `/Library/Developer/DeveloperDiskImages/iOS_DDI/Restore`，可用 `--restore` 指定同一版本的其他路径。
- 也可以从自己的 Xcode 将 Restore 文件夹保存到手机「文件」，在「设置 → 手机恢复 → 手动导入镜像」选择文件夹。助手只取配套清单内的文件。清单和四个载荷都要通过 SHA-384 校验。

```bash
python3 Scripts/prepare_image.py --check-only
python3 Scripts/prepare_image.py --device "$DEVICE_UDID"
```

使用 Xcode GUI 前先运行对应的 `build_recovery.sh` 命令，修改 Rust 源码后也需要重跑。打包脚本自动构建真机静态库。更新依赖后执行 `python3 Scripts/recovery_notices.py` 重建第三方许可汇总。

### 真实样本

项目使用的中文云·原神样本包含 14 张 2853×2007 内屏图和 1 张 2034×1398 外屏图。完整截图不入库。内置识别特征来源、移动端适配范围和测试限制见[验证记录](VERIFICATION.md)。

```bash
swift run touch-replay --measure /path/to/IMG_9419.PNG
swift run touch-replay --make-inner /path/to/IMG_9420.PNG /path/to/IMG_9419.PNG /tmp/InnerScreen.json
python3 Scripts/check_screens.py --inner /path/to/inner-screenshots
bash Scripts/benchmark_dialogue.sh /path/to/inner-screenshots
bash Scripts/benchmark_choices.sh /path/to/single-choice.png /path/to/IMG_9419.PNG
python3 Scripts/check_screens.py --teleport /path/to/probe-core/tests/fixtures/teleport
```

| 原图 | 预期行为 |
|---|---|
| IMG_9419 | 遇到选项停下。开启普通分支后识别“先跟着娜斯佳走吧。”，建议落点约 (2151, 1484)。 |
| IMG_9420、9421 | 同一句台词在「播放中」与「自动」状态下均应能识别。 |
| IMG_9422 | 字幕消失，等待下一帧。 |
| IMG_9423、9424 | 不同画面背景，均为普通对白。 |
| IMG_9432 | 黑幕旁白，在底部“点击后继续”处触摸。 |
| “转动花瓶”截图 | 自动选择打开时点右侧短句，关闭时停下，不触发普通推进。 |
| 外屏、内屏单独调查 | 命中放大镜旁的“调查”。 |
| IMG_9452、9453 | 单独宝箱及宝箱与调查同屏。关闭开箱后仅第二张可点调查。 |
| IMG_9454 | 识别流放者之杯、精锻用良矿，忽略左侧的获得提示。 |
| IMG_9456、9457 | 从重叠列表选神像、在独立的锚点详情核对传送按钮。 |

回放工具显示处理图上的像素坐标，触摸按相对位置映射到面板。下列命令使用 Bash，目录中需有两张调查图和五张编号图。普通剧情和黑幕基准沿用之前的输入目录。

备好以下七张大世界与地图样本，加上凯瑟琳菜单 `guild.jpg` 和非游戏负例 `other.jpg` 后，可在项目根目录直接运行 `bash Scripts/check_cloud.sh /path/to/cloud-screens`。这个脚本只做本地回放，不安装 App、不发触摸。单独运行各项或核对特征时可参考以下命令。

其中 `LiveBench` 会将样本转为 JPEG，预热一次，再统计三次解码与识别耗时的中位数，单位为毫秒。同目录可选放入 `IMG_9420.PNG`、`IMG_9421.PNG`、`IMG_9423.PNG`、`IMG_9424.PNG` 和名为 `choice.png` 的「转动花瓶」截图，测试启用邀约后的普通对白、指定选项和暂停词。

```bash
screens=/path/to/cloud-screens
field=("$screens/outer.png" "$screens/inner.png" "$screens"/IMG_945{2,3,4,6,7}.PNG)
CLOUD=1 WORLD_TOOLS=1 LIVE_SIZE=1 swift run touch-replay "${field[@]:0:5}"
CLOUD=1 LIVE_SIZE=1 swift run touch-replay --pages "${field[@]:5:2}"
swift build -c release -j 1
bin="$PWD/.build/release"
swiftc -O -I "$bin" -L "$bin" -lTouchCore Scripts/FieldBench.swift -o "$bin/field-bench"
"$bin/field-bench" "${field[@]}"
# 以下两张图只来自自己提供的凯瑟琳菜单和非游戏负例
swiftc -O -I "$bin" -L "$bin" -lTouchCore Scripts/GuildBench.swift -o "$bin/guild-bench"
"$bin/guild-bench" "$screens/guild.jpg" "$screens/other.jpg"
swiftc -O -I "$bin" -L "$bin" -lTouchCore Scripts/DailyBench.swift -o "$bin/daily-bench"
"$bin/daily-bench" "$screens/guild.jpg" "$screens/other.jpg" "${field[4]}" "${field[3]}"
swiftc -O -I "$bin" -L "$bin" -lTouchCore Scripts/PickupStackBench.swift -o "$bin/pickup-stack-bench"
"$bin/pickup-stack-bench" "${field[4]}" "${field[3]}"
swiftc -O -parse-as-library -I "$bin" -L "$bin" -lTouchCore QA/Fixture/DailyScreens.swift Scripts/PanelBench.swift -o "$bin/panel-bench"
"$bin/panel-bench" "$screens/guild.jpg" "${field[3]}"
# 复核本版内置的局部识别特征。输出路径必须尚不存在。
swiftc -O Scripts/ExtractInteractions.swift -o "$bin/extract-interactions"
output="$(mktemp -d)"
"$bin/extract-interactions" "$screens/guild.jpg" "${field[4]}" "${field[5]}" "$output/cloud.json" "${field[3]}" "$output/daily.json"
cmp "$output/cloud.json" Core/Resources/CloudInteractions.json
cmp "$output/daily.json" Core/Resources/DailyUI.json
swiftc -O -I "$bin" -L "$bin" -lTouchCore Scripts/ReactionBench.swift -o "$bin/reaction-bench"
"$bin/reaction-bench" "${field[@]}" "$screens/guild.jpg" "$screens/other.jpg"
```

触屏拾取另用 [IannTao/Paimon 的公开 Android 测试帧](https://github.com/IannTao/Paimon/tree/a283ce4d54c93b4e5f36770c7a1ce4e3b8d122b4/probe-core/tests/fixtures/pickup) 做过本地回放。没有复制其实现或把图片随 App 分发。用 `python3 Scripts/check_screens.py --pickup /path/to/pickup` 可重复检查。连续帧回放按文件名中的原始时间评估冷却策略，不含设备读屏、推理耗时或真实点击。

### 隔离模拟器

`TouchUITests` 驱动助手内三个原创示例，检查未标定时的禁用状态、普通拾取、剧情推进和分支停下。另有 `TouchProbe` 与 `TouchFixture`，只构建到模拟器。默认场景要求接收方收到两次实际点按。Duo 剧情场景要求四次普通推进、一次黑幕继续，并在分支处停下。基础操作场景使用原创的测试页面。工具只认专用测试应用的固定 Bundle ID。

```bash
export TEST_RUNNER_DEVICE_FRAMEWORK_DIR="$(xcrun --sdk iphonesimulator --show-sdk-platform-path)/Developer"
xcodebuild test -scheme BetterGI-iOS -project BetterGI-iOS.xcodeproj \
  -destination "platform=iOS Simulator,id=$SIMULATOR_UDID" -parallel-testing-enabled NO -jobs 1
xcodebuild build -scheme TouchProbe -project BetterGI-iOS.xcodeproj \
  -destination "platform=iOS Simulator,id=$SIMULATOR_UDID" -configuration Debug \
  -derivedDataPath build/QA -jobs 1
python3 Scripts/probe.py "$SIMULATOR_UDID" build/QA/Build/Products/Debug-iphonesimulator
python3 Scripts/probe.py "$SIMULATOR_UDID" build/QA/Build/Products/Debug-iphonesimulator --basics
# 在专用 Duo 模拟器上，用上述内屏截图复核四次普通推进、一次黑幕和分支暂停
python3 Scripts/probe.py "$SIMULATOR_UDID" build/QA/Build/Products/Debug-iphonesimulator --inner /path/to/inner-screenshots
# 用“转动花瓶”原图单独检查一次选项触摸及后续两帧无误点
python3 Scripts/probe.py "$SIMULATOR_UDID" build/QA/Build/Products/Debug-iphonesimulator --choice /path/to/single-choice.png
# 模拟云游戏的压缩及小幅偏移，要求两帧分别识别
python3 Scripts/probe.py "$SIMULATOR_UDID" build/QA/Build/Products/Debug-iphonesimulator --choice /path/to/single-choice.png --moving
# 只运行 iOS 版 Vision 和点击策略，无需跨应用触摸
bash Scripts/benchmark_choices.sh --simulator "$SIMULATOR_UDID" build/QA/Build/Products/Debug-iphonesimulator \
  /path/to/single-choice.png /path/to/IMG_9419.PNG
# 使用上述七张图，核对八次触摸与负例
products=build/QA/Build/Products/Debug-iphonesimulator
python3 Scripts/probe.py "$SIMULATOR_UDID" "$products" --field "${field[@]}"
# 可在专用 Duo 模拟器附带核对耗时明细。输出文件须不存在。
python3 Scripts/probe.py "$SIMULATOR_UDID" "$products" --field "${field[@]}" --timing-report "$products/timings.png"
# 在识别中断后重读凯瑟琳截图，核对进入派遣、领取、再次派遣和商店负例
python3 Scripts/probe.py "$SIMULATOR_UDID" "$products" --guild "$screens/guild.jpg"
# 插入一次切换系统设置、回到助手修改参数和 65 秒暂停
python3 Scripts/probe.py "$SIMULATOR_UDID" "$products" --field "${field[@]}" --resume
# 使用双行掉落原图。模拟拾取成功，以及上方点击后列表未收起时的逐件补拾
python3 Scripts/probe.py "$SIMULATOR_UDID" "$products" --batch "${field[4]}"
python3 Scripts/probe.py "$SIMULATOR_UDID" "$products" --batch "${field[4]}" --keep-list
# 凯瑟琳原图后接 12 个原创测试步骤，最后显示商店负例
python3 Scripts/probe.py "$SIMULATOR_UDID" "$products" --daily "$screens/guild.jpg"
# 同一轮模拟尘歌壶、委托领奖后进入派遣、两行礼物和上钩提竿
python3 Scripts/probe.py "$SIMULATOR_UDID" "$products" --journey "$screens/IMG_9453.PNG" "$screens/guild.jpg"
# 模拟没有按钮时的短距离接近，接收端先核对摇杆动作，再显示原有宝箱行
python3 Scripts/probe.py "$SIMULATOR_UDID" "$products" --movement "${field[3]}"
# 原创火候条动态测试
python3 Scripts/probe.py "$SIMULATOR_UDID" "$products" --cook
```

仅在空白专用模拟器运行联调。输入图会临时复制到专用接收端，脚本在退出时清理。`--resume` 还会打开模拟器系统设置以检查失焦暂停。正式设备包不包含测试应用。普通剧情基准的三张桌面负例默认来自同级桌面项目的 `tests/fixtures`，可用 `DESKTOP_FIXTURES` 指定外部目录。

### 设备准备与后台联调

专用模拟器中运行以下命令，先按上文生成 TouchProbe。第一轮不开启定位，第二轮只为测试程序模拟「始终允许」，结束后重置测试授权。程序会打开并关闭两次 Poki 测试会话，测试静音音频中断恢复，在模拟器系统设置前台期间核对后台心跳，最后检查资源释放。

```bash
python3 Scripts/check_setup.py "$SIMULATOR_UDID" "$products"
python3 Scripts/check_setup.py "$SIMULATOR_UDID" "$products" --location
```

XCUITest 自身会占用自动化通道。测试应用的实际准备、只观察和实时活动停止应单独运行，勿与 XCUITest 并行。下面只对指定模拟器生效，需要使用单独的空白测试设备。设备版不会编入此入口。

```bash
xcodebuild build -project BetterGI-iOS.xcodeproj -scheme BetterGI-iOS \
  -destination "platform=iOS Simulator,id=$SIMULATOR_UDID" -configuration Debug \
  -derivedDataPath build/SetupQA -jobs 1 'SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) DEBUG BGI_SETUP_QA'
xcrun simctl install "$SIMULATOR_UDID" build/SetupQA/Build/Products/Debug-iphonesimulator/BetterGI-iOS.app
SIMCTL_CHILD_BGI_SETUP_ONLY=1 \
SIMCTL_CHILD_POKI_SIMULATOR_DEVELOPER_DIR="$TEST_RUNNER_DEVICE_FRAMEWORK_DIR" \
  xcrun simctl launch --terminate-running-process "$SIMULATOR_UDID" com.edint.BetterGITouch -deviceGuideSeen NO
# 完成后检查本轮日志
data="$(xcrun simctl get_app_container "$SIMULATOR_UDID" com.edint.BetterGITouch data)"
cat "$data/Documents/setup-integration.log"
```

同一独立构建还可以用下面的命令验证镜像完整性、替换失败后的保留策略、测试用钥匙串项目的写入和移除、主动取消、只读授权和停止清理。模拟器需单独创建并命名为 `BGI Recovery QA ` 加本次标记。不能与 XCUITest 同时运行。脚本拒绝覆盖已有配对，不向 Apple 请求签名，不会执行真机配对。

```bash
python3 Scripts/check_recovery.py "$SIMULATOR_UDID" build/SetupQA/Build/Products/Debug-iphonesimulator
```

## 许可与边界

代码采用 AGPL-3.0-only。见 [LICENSE](../LICENSE)、[Poki 的署名与修改说明](../Vendor/Poki/NOTICE.md)、[恢复组件的第三方许可](../Vendor/DeviceRecovery/Recovery-Licenses.txt)、[BetterGI 来源及处理说明](../Vendor/BetterGI/NOTICE.md) 和 [GPLv3](../Vendor/BetterGI/GPL-3.0.txt)。游戏商标与素材权利归原权利人。截图提取的微型灰度特征仅用于界面识别。对外分发前须核对第三方数据及素材授权，并履行相应源代码义务。
