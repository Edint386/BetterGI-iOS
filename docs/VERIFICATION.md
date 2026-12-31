# BetterGI for iOS 0.7.0（构建 12）

[使用指南](GUIDE.md) · [模拟器接收记录](simulator-070.csv) · [测试明细](tests-070.log) · [上一版](VERIFICATION-0.6.2.md)

## 这次解决的问题

- **拾取和调查**　图标有时会被读作「•」或逗号。手动标定行只有在像素中能找到真实间隙，且同一帧中去掉图标后重新读到完整允许名称，才采用复读结果。不会一律删除首字符。
- **宝箱**　Vision 可能把「精致的宝箱」读成「精致的宝籍」，即使评分很高也会漏字。现在要求文字能指明类别，再用本机字体逐字核验同一行的实际画面。只命中「宝」字、图像形状相近或手动标记缺失都不足以代替完整识别。手动标定时先检查所标图标，若画面还符合云原神布局，继续利用原有行图标。手动标定仍需两帧确认。
- **剧情**　可以保留黑幕和分支处理，关掉无选项对白的自动推进。增加金色气泡优先、同组选项稳定随机选择、普通对白及普通和邀约选项的独立阅读等待。改设置、换选项或中断画面后重新确认。
- **传送**　支持调整重叠列表等待时间与详情页等待时间。后者从选点派发回执开始计时，旧画面不能用于传送。
- **委托和派遣**　助手本轮先发出委托领取并收起结果后，60 秒内回到凯瑟琳菜单，可以略过仍显示黄色的委托行进入派遣。仅看到菜单、观察模式或操作中断都不会建立这项凭据。

## 上游与触屏实现

对照 [BetterGI 68f4c8d5](https://github.com/babalae/better-genshin-impact/tree/68f4c8d51e4898b8a9ebb5a6f0c33b7ea49dcac4/BetterGenshinImpact/GameTask)。移动端根据可见控件和新画面决定触摸位置，新增实验功能默认关闭。

| 上游 | iOS 已适配 | 仍需手动或尚未验证 |
|---|---|---|
| [AutoSkip](https://github.com/babalae/better-genshin-impact/blob/68f4c8d51e4898b8a9ebb5a6f0c33b7ea49dcac4/BetterGenshinImpact/GameTask/AutoSkip/AutoSkipTrigger.cs) | 普通对白、黑幕、普通气泡选择、邀约路线和凯瑟琳菜单 | 只有图标而无普通气泡的特殊任务选项可能需要手动选择，未实现剧情摘要 |
| [QuickTeleport](https://github.com/babalae/better-genshin-impact/blob/68f4c8d51e4898b8a9ebb5a6f0c33b7ea49dcac4/BetterGenshinImpact/GameTask/QuickTeleport/QuickTeleportConfig.cs) | 云原神 Duo 重叠选点和详情确认，默认等待 200 和 50 毫秒 | 其他画幅需自行选择目标，未移植桌面快捷键 |
| [QuickSereniteaPot](https://github.com/babalae/better-genshin-impact/blob/68f4c8d51e4898b8a9ebb5a6f0c33b7ea49dcac4/BetterGenshinImpact/GameTask/QuickSereniteaPot/QuickSereniteaPotTask.cs) | 可选打开背包、切小道具、选择和放置、明确方向进出一次 | 无文字需学习图标，通用弹窗手动处理 |
| [AutoFishing](https://github.com/babalae/better-genshin-impact/blob/68f4c8d51e4898b8a9ebb5a6f0c33b7ea49dcac4/BetterGenshinImpact/GameTask/AutoFishing/Behaviours.cs) | 两个已学习的触屏控件和中文上钩提示同时成立后提竿 | 自己选饵、抛竿和控拉力。未在真机游戏验证上钩窗口 |
| [QuickClaimReward](https://github.com/babalae/better-genshin-impact/blob/68f4c8d51e4898b8a9ebb5a6f0c33b7ea49dcac4/BetterGenshinImpact/GameTask/QuickClaimReward/OneKeyClaimRewardTask.cs) | 已知免费页面的文字按钮和指定页面的一列已标记礼物，每个位置只尝试一次 | 不自动滚动，不处理付费和自选奖励。不同页面要分别标记 |

## 性能对照

关掉测试模拟器后，在同一台 Mac 上用 [LiveBench](../Scripts/LiveBench.swift) 交替测试 0.6.2 和 0.7.0 的 Release 核心。两版各 12 轮，每轮 20 个判断都符合预期。每个样本按质量 0.5 编码成 JPEG，预热一次，取连续 3 次独立解码与识别的中位数。下表是同组所有样本和轮次的中位数。[全部 24 轮记录](performance-070.csv)

| 场景 | 0.6.2 | 0.7.0 |
|---|---:|---:|
| 调查、开箱、拾取和传送 | 7.9 ms | 8.3 ms |
| 启用额外交互时的调查和混合行 | 8.5 ms | 8.8 ms |
| 只开页面功能，排除大世界和地图 | 7.5 ms | 7.5 ms |
| 启用邀约时遇到普通对白 | 26.8 ms | 26.7 ms |

基础组的中位数增加了约 0.4 毫秒。这里没有计入读屏、确认多帧、触摸和云游戏响应。手动标定的疑似漏字或图标粘连还可能额外触发图像核对或小范围文字复读。

## 验证结果

- 在独立导出的源码目录中重新生成三份上游名单，内容与设备构建一致。150 项 Swift 测试通过。模拟器分批通过 5 项界面测试，覆盖云原神预设、全拾取高度、阅读等待、尘歌壶与钓鱼设置、礼物图标学习入口。首次模拟器曾无法取得应用进程，换用新建的专用模拟器完成复测。
- [手动标定回放](../Scripts/WorldTextBench.swift)用系统字体绘制 5 类宝箱、薄荷和调查。在 2034×1398、2853×2007、2622×1206 三种画幅和两种 JPEG 质量下，0.6.2 识别并给出正确动作 10/42，0.7.0 为 42/42。两版在 42 个错字、交互和消费提示对照中均未误点。这些合成样本用于复现文字识别问题，不代表真实游戏命中率。
- 实际云原神截图及衍生变体通过 35 个大世界和地图单帧、28 组相邻帧、37 个原有对照和新增的 10 个手动标定检查。凯瑟琳菜单 31 项、日常 64 项、多行拾取 12 项、实时 JPEG 回放 20 项通过。实际游戏宝箱素材只覆盖普通宝箱。
- 剧情回放 17 个正例、8 个对照，黑幕 3 个正例、3 个负例。两张短选项图的 38 个变体、30 组相邻帧及关闭自动选择后的 38 个检查均符合预期。
- 在 iOS 27.2 Duo 模拟器中，两个独立测试应用核对 42 次触摸的动作、序号、落点以及分段计时。扩展流程中的 13 次触摸依次经过尘歌壶 5 步、每日委托与派遣 5 步、两个礼物和一次提竿。重复显示已点过的图标和上钩提示时没有重复操作。另验证切到系统设置、返回助手修改开箱开关、等待超过 1 分钟后自动恢复。其余用例覆盖调查、开箱、逐件拾取、全拾取后补拾、传送、普通对白、黑幕、展示分支时暂停、短选项、丢帧恢复和商店负例。
- iPhone Duo 从 0.6.2（11）覆盖升级到 0.7.0（12）。已核对主程序和实时活动扩展的签名、应用版本、启动进程和升级前后设置摘要。未在真机操控游戏。

测试控件混合使用本地截图、遮挡与合成页面。模拟器时间包含测试机负载。真实云游戏的画质、网络延迟、礼物图标状态、钓鱼时机、派遣和尘歌壶响应仍需用游戏画面核对。
