# 触屏助手 0.2.0 验证记录

版本 0.2.0（构建 3）已用原签名团队在 iPhone Duo 上从 0.1.1（构建 2）覆盖更新。通过设备端安装列表、启动回执与进程检查。未在用户真实账号里执行游戏操作。普通剧情、黑幕和截图恢复使用同一条本地读屏路径。已保存上版的[验证记录](VERIFICATION-0.1.1.md)，避免把不同版本的测试数字混在一起。

## 按 Windows 上游复核剧情

核对版本为 babalae/better-genshin-impact 的 [abb0be2](https://github.com/babalae/better-genshin-impact/commit/abb0be2b72bcf02e14e561c3ba67a210393ada0a)，提交时间为 2026-12-30 11:46 UTC。

| 上游证据 | iPhone 处理 |
|---|---|
| [OnCapture](https://github.com/babalae/better-genshin-impact/blob/abb0be2b72bcf02e14e561c3ba67a210393ada0a/BetterGenshinImpact/GameTask/AutoSkip/AutoSkipTrigger.cs#L287-L326) 在剧情识别后做 200 ms 节流，[确认前等待](https://github.com/babalae/better-genshin-impact/blob/abb0be2b72bcf02e14e561c3ba67a210393ada0a/BetterGenshinImpact/GameTask/AutoSkip/AutoSkipConfig.cs#L102-L111) 默认 0 | 普通推进下限由 400 ms 改为 200 ms，每次只使用刚读到的有效画面。截图、识别、前台复核、系统触摸各有额外开销。 |
| [IsInTalkUi](https://github.com/babalae/better-genshin-impact/blob/abb0be2b72bcf02e14e561c3ba67a210393ada0a/BetterGenshinImpact/GameTask/Common/BgiVision/BvStatus.cs#L349-L353) 识别隐藏 UI 图标，[ProcessCapture](https://github.com/babalae/better-genshin-impact/blob/abb0be2b72bcf02e14e561c3ba67a210393ada0a/BetterGenshinImpact/GameTask/AutoSkip/AutoSkipTrigger.cs#L390-L445) 用空格或交互键推进 | Duo 识别眼睛和气泡，优先处理分支，普通对白首帧就可点按，保留空字幕转场和重复目标保护。游戏触摸落点为宽 50%、高 94.3%。 |
| [ClickBlackGameScreen](https://github.com/babalae/better-genshin-impact/blob/abb0be2b72bcf02e14e561c3ba67a210393ada0a/BetterGenshinImpact/GameTask/AutoSkip/AutoSkipTrigger.cs#L478-L504) 单独处理非对话界面的黑幕。中间三分之一的灰度为 0 的像素占比须在 [0.5, 0.98999) 内，与上一次相关点击相隔超过 1200 ms | 用户原图 IMG_9432 的灰度零值占比为 96.51%。触屏版保留比例区间，允许灰度≤12 的压缩黑边残差，另核对中央亮字与底部“点击后继续”的形状，不需要眼睛或全文识别。连续黑幕使用独立 1.2 秒限频。 |

上游还可能因[人声等待、近期对话与提交物品等分支](https://github.com/babalae/better-genshin-impact/blob/abb0be2b72bcf02e14e561c3ba67a210393ada0a/BetterGenshinImpact/GameTask/AutoSkip/AutoSkipTrigger.cs#L333-L384)提前返回。触屏版没有自动提交物品，也不根据黑色比例盲点整个屏幕。

## 实机截图离线回放

[逐帧结果](screen-results-020.log) · [压力样本](dialogue-020.log) · [处理尺寸对照](sample-sizes.log)

- 2853×2007 原图与实际读屏处理入口均正确区分 4 张普通剧情、1 张选项、1 张空白转场和 1 张黑幕。开启普通对白选择后，9419 点在已识别的选项内。9432 建议点在原图约 (1426, 1796)，避开上方系统状态浮窗。
- 普通剧情 17 个正例通过，8 个负例未误推进；合成逐字显示每 250 ms 一张，共 8 张都具备触发条件。黑幕原图、JPEG 和小偏移 3 个正例命中，遮住底部提示、遮住中央白字、模拟纯黑的 3 个负例均暂停。原图用于校准，变体属于回归测试，不能外推为总体识别率。
- 同一台 Mac 对 7 张原图及 14 张 JPEG 变体交错测试，三个尺寸判断一致。长边从 1138 降到 569 后，本轮 JPEG 解码和识别中位数从 167.84 ms 降至 34.09 ms。PNG 较慢，且受资源负载影响显著。读取按钮和选项文字时继续从同一帧取高清区域。
- [公开手机地图样本](https://github.com/IannTao/Paimon/tree/a283ce4d54c93b4e5f36770c7a1ce4e3b8d122b4/probe-core/tests/fixtures/teleport) 共 24 张，只有两张可用的锚点详情提出传送，均命中 (1045, 511)。重叠列表、暗下去的加载转场、未选地图及大世界等其余 22 张均未触发。[拾取样本](https://github.com/IannTao/Paimon/tree/a283ce4d54c93b4e5f36770c7a1ce4e3b8d122b4/probe-core/tests/fixtures/pickup) 4 张中仅完整提示被选中，另 21 帧按原始节奏离线回放只提出 1 次点击。以上公开图片来自 Android 手机，未随包分发。

## 截图期间显示变化

在原生组件 [InProcess.m](../Vendor/Poki/InProcess.m) 中，方向或窗口变化、面板查询失败、全屏区域未确认或截图请求已更新，都可能使原版返回同一个错误。0.1.1 没有保留具体分支，系统设备历史日志需要管理员权限，因此无法判定当时是哪一个原因。

现有实现区分原因并记录重检次数。通过 [DisplayRecovery.swift](../Core/DisplayRecovery.swift) 丢弃异常帧、重置画面缓存与尚未完成的动作确认，先核对截图几何，再做 OCR。连续两张新鲜、方向和范围一致的截图才会恢复。8 秒内未恢复会中止。离开游戏、设备锁定、会话改变及触摸已发出但结果未知时不会按这个逻辑重发。

## Duo 真实截图跨应用测试

[控制端与接收端完整记录](duo-story-020.log)

两款专用测试应用在 iPhone Duo / iOS 27.2 模拟器独立运行。接收端将用户的内屏截图缩放到 2034×1398 的外屏展示，用黑色区域遮挡原图右下 UID。只有触摸命中本页预期位置才会翻页。控制端通过 Poki 读屏和触摸，测试目标限定为接收应用。没有控制真机里的游戏。

| 输入图 | 截图耗时 | 识别耗时 | 接收方实测 |
|---|---:|---:|---|
| 9420 普通对白 | 421 ms | 500 ms | 首次命中 |
| 9421 普通对白 | 633 ms | 41 ms | 间隔 792 ms |
| 9432 黑幕 | 322 ms | 30 ms | 间隔 650 ms，点中“点击后继续” |
| 9423 普通对白 | 394 ms | 42 ms | 间隔 882 ms |
| 9424 普通对白 | 331 ms | 49 ms | 间隔 676 ms |
| 9419 分支 | 394 / 577 ms | 34 / 0 ms | 停在分支，后两帧无操作 |

本轮由系统自然报告多次“画面与当前面板不一致”，确认两帧稳定后成功恢复。更早的联调还遇到过模拟器系统迁移异常、会话超时和面板超过 8 秒未恢复。这些情况下任务会停下。五次有效触摸之间的中位间隔为 734 ms。旧版另一次四帧联调中位间隔约 715 ms；画面组合与系统负载不同，没有证据表明端到端触摸间隔已按节流比例减半。

## 日常操作联调

[首次接收端记录](basics-run.log) · [最终联调完整记录](basics-final.log)

在独立 iPhone 17 模拟器测试 App 上，控制端使用与手机应用相同的 Poki 读屏和点按代码，接收方由实际触摸推进测试页面。记录到的 8 个目标依次为宝箱、调查、锚点传送、邮件领取、收起奖励、纪行领取、派遣领取、再次派遣。第一条识别后人为制造一次显示变化，恢复期间没有触摸。测试过程中系统还报告过全屏区域暂未确认，均在重新核对后继续。

最后一页显示“活动商店”和“全部领取”，接收端没有第九次触摸。早期验收脚本误把一种特定的等待文案当成通过条件。修正后按接收方原始事件、操作顺序、丢帧恢复和负例连续有效帧复核通过。重新运行整轮也收到 8 次正确命中，最后商店界面连续 3 帧没有点击。设备读屏和 OCR 在繁忙模拟器里可能超过 1.25 秒，超时帧未触发真实输入。测试只验证合成界面和识别链路，不能证明真实游戏已领取奖励或完成传送。

## 界面和设置

独立 iPhone 17 模拟器的两项界面测试通过。首次打开[常用功能](screens/020-features.png)，启用快速传送，退出并重新启动助手，核对开关保持开启，然后关闭。另检查[派遣相关开关](screens/020-expedition.png)随主开关联动，以及[助手首页](screens/020-home.png)、拾取和剧情演练、选项暂停。旧设置兼容由 Swift 单元测试覆盖。没有读取真机用户偏好来确认具体每项配置。

## 设备包

- 已签名 IPA 的 SHA-256 为 `8e9922ea33f2ef49aff632b0814a56bfaf16546e32dfb7a842cf8d7fa4550f37`。
- 设备包内标识、签名证书、描述文件、权限和上一版一致。签名后重新解压，严格验签并逐个比对资源。完整用户截图、模拟器接收应用和签名私钥不随包分发。

## 运行和安装边界

Swift 核心 38 项测试通过。包含旧版设置迁移、黑白名单、全名与上下文校验、关键词歧义、双帧确认、领取后操作窗口、黑幕节流以及截图变化恢复。普通游戏与云游戏的 UI、显示缩放、语言、延迟和后台调度仍可能导致漏检。未使用真实游戏执行购买、领取、消耗或自动点击。
