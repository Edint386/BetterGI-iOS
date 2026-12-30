# 触屏助手 · BetterGI Touch

当前版为 0.2.1（构建 4）。这是独立的 iPhone 原型，目标为 iOS 18 及以上的中文触屏界面。用 SwiftUI、Vision 和 Poki 的本地控制组件工作，不需要模型账号、推理服务、剪贴板、照片库全量访问或桌面端 Python 进程。Duo 预设支持的剧情和选项无需手动标定。

[验证记录](docs/VERIFICATION.md) · [首页](docs/screens/020-home.png) · [常用功能](docs/screens/020-features.png) · [再派遣开关](docs/screens/020-expedition.png) · [拾取预览](docs/screens/020-pickup.png) · [剧情预览](docs/screens/020-dialogue.png) · [分支暂停](docs/screens/020-branch.png)

## 使用步骤

1. 首先在「设置」匹配实际客户端。国服、云·原神、国际服和国际云版使用各自的应用标识，当前规则按中文界面识别。
2. **只跑剧情**时打开「推进剧情」和「使用 Duo 内外屏剧情预设」，可以关掉拾取。剧情默认包含黑幕旁白。要自动点右侧的对白气泡，在「常用功能 → 对白选择规则」打开「选择普通对白」。如果只想处理单个气泡，选择「只选唯一选项」。关闭此开关仍可推进无分支的普通剧情。
3. 在「常用功能」里按需打开宝箱、调查、传送或奖励功能，初次升级这些开关均关闭。普通对白选择规则和拾取名单也可在这里调整。修改后会自动保存在本机。
4. 拾取、宝箱和调查共用大世界标记。在「标定」导入完整的触屏截图，点左上角的固定菜单图标并保存，避开小地图。没有标记时，这些功能只提供观察建议。页面功能不要求手动标记。
5. 打开游戏，进入要操作的页面。切回助手选「只观察」，首次文字识别加载时留在助手页。收到切换提示后，在 15 秒内切回全屏横向游戏。返回助手会停止并显示本轮记录。
6. 核对预览后再选「开始点击」并确认。即使接收到了系统触摸回执，也请在游戏里核实领奖和派遣结果。第三方自动化存在误操作和账号处罚风险。

## 如何判断与点击

| 功能 | 触发条件 | 处理方式 |
|---|---|---|
| 普通对白 | Duo 左上角眼睛、字幕首批笔画可见且没有分支 | 首帧即可推进，最短间隔 200 ms，不等待底部菱形或整句 OCR |
| 黑幕旁白 | 中间三分之一主要为黑色、有中央亮字，且底部有“点击后继续”字形 | 点继续文字，黑幕之间至少 1.2 秒。纯黑和加载页不点 |
| 对白选项 | 识别到气泡与清晰文字，开启「选择普通对白」 | 最上方、最下方、只选唯一项或只选优先词。暂停词、敏感词和歧义优先阻止操作 |
| 普通物品 | 大世界标记、完整名称命中白名单 | 从上到下点第一件符合条件的物品，再重新观察。可追加常用材料，不拾取名单优先 |
| 宝箱和调查 | 大世界标记、宝箱名称或单独的“调查” | 两个独立开关。不把开启挑战、地脉之花、提交物品当作普通拾取 |
| 快速传送 | 手动选择目标后的锚点或七天神像详情页，右下角唯一“传送”按钮 | 仅点确认传送，不选重叠列表，不拖动地图 |
| 邮件和纪行 | 手动进入相应页面，核对标题和下方“全部领取”或“一键领取” | 只点已识别的按钮，不删除邮件、不付费、不代选奖励 |
| 探索派遣 | 自行进入探索派遣页，左下有“全部领取”或“一键领取” | 可选“领取后再次派遣”，不进入任务、不自行选择角色 |
| 收起领取结果 | 本轮已经发出领取操作，检测到奖励标题和明确的空白继续提示 | 领取后 12 秒内有效。再派遣同样需要本轮已确认的派遣领取记录 |

页面、拾取和分支都需要两帧相符。保护范围包括客户端、锁屏状态、方向、面板、画面年龄及同一目标的重复次数。截图期间系统暂时无法确认显示区域时，会丢弃旧画面并暂停点按。只有连续两张新的全屏横向截图布局一致，才重新识别。8 秒内未恢复则停止。切离游戏、锁屏、会话变化或触摸结果不明确会停止，不重发结果未知的触摸。

Duo 先用最长边 569 像素的小图做快速判断，只在需要文字时从同一帧取高分辨率内容。普通对白和黑幕不读整句文字。截图预览与实机触控落点按屏幕比例换算。其它比例可在标定页保存剧情和气泡标记。切换客户端后重新核对。首页会显示读屏、识别、触摸回执耗时和被丢弃的过期帧数。

### 右侧只有一个带括号的短选项

例如“（转动花瓶。）”仍按选项处理。0.2.1 先读取完整文字行，读不清时在同一帧复读一次。对于带括号的低分行，复核时避开最右边的括号。两次都有字时要求位置重叠、正文和数字一致，至少有一次置信度达到 0.50。选项之间仍有 1.5 秒间隔，普通对白切到选项无需额外等满 1.5 秒。选择前仍要在两张有效截图上确认，选项看不清时停下，不会改点下方字幕。

## 为什么原来碰到黑幕会停下

直接对照了 [BetterGI 上游的 200 ms 节流](https://github.com/babalae/better-genshin-impact/blob/abb0be2b72bcf02e14e561c3ba67a210393ada0a/BetterGenshinImpact/GameTask/AutoSkip/AutoSkipTrigger.cs#L287-L326)、[对话推进](https://github.com/babalae/better-genshin-impact/blob/abb0be2b72bcf02e14e561c3ba67a210393ada0a/BetterGenshinImpact/GameTask/AutoSkip/AutoSkipTrigger.cs#L390-L445)和[独立黑屏判定](https://github.com/babalae/better-genshin-impact/blob/abb0be2b72bcf02e14e561c3ba67a210393ada0a/BetterGenshinImpact/GameTask/AutoSkip/AutoSkipTrigger.cs#L478-L504)。这是 Windows 源码的触发条件，设备上的截图、后台调度和触摸都要额外耗时。

黑幕中没有左上角眼睛图标。上游在画面中间三分之一统计纯黑像素，50% ≤ 比例 < 98.999% 时才有资格发出鼠标操作。手机端考虑 JPEG 压缩因素，将灰度不超过 12 计为暗色，并且要求中央的白字与底部的继续提示同时成立。不会把纯黑画面、普通加载页或缺少继续提示的暗场当作可点击黑幕。相同目标保留重复次数限制。

[点击后继续的特征](Core/Resources/Intertitle.json)仅保存 46×12 灰度字形和定位参数。其来源为本机提供的 9432 截图。用户完整图片、UID 和系统通知不随包分发。

## Poki 可行性

核对了 [JosssphZhou/poki](https://github.com/JosssphZhou/poki/tree/4c3b0142964e7cf15f2a33d5f116831b3b387bfc) 的原生控制路径、Swift 包装、iPhone 指南和构建配置。手机应用内无法仅靠 SwiftUI 公开接口点按其他 App。Poki 的本地实现依赖系统开发者框架及用户授权的 UI 自动化会话。它可以取得截图、前台标识、屏幕几何和一次触摸的回执，适合低频的拾取与剧情点击。短时原型具备工程可行性。开发者服务、后台时间与实际游戏响应仍需逐台确认。

- [原生会话](https://github.com/JosssphZhou/poki/blob/4c3b0142964e7cf15f2a33d5f116831b3b387bfc/native/ios-app/Poki/Native/InProcess.h) 的 `prepare` 可能由系统请求授权。助手不会询问或记录密码，不尝试解锁设备。
- [框架加载](https://github.com/JosssphZhou/poki/blob/4c3b0142964e7cf15f2a33d5f116831b3b387bfc/native/ios-app/Poki/Native/RecoveredNative.m) 需要设备上的 Developer Disk Image 可用。请在 iPhone 开启开发者模式，在 Xcode 的设备窗口完成信任和设备准备。若 iOS 提供「开发者 → 启用 UI 自动化」，需要允许。非公开接口可能随 iOS 版本改变。
- [完整 Poki 的安装条件](https://github.com/JosssphZhou/poki/blob/4c3b0142964e7cf15f2a33d5f116831b3b387bfc/docs/iphone-guide.md) 还涉及配对、本地连接和镜像准备。本原型裁剪到已具备开发者框架的场景，没有接入 Poki 的 Rust 启动器、VPN、自配对、自动重挂镜像或签名续期。遇到 `developer_framework_unavailable` 时只能做离线预览，不能承诺脱离电脑、重启后或任意侧载方式均可直接使用。
- iOS 26 以上尝试申请系统可见、可取消的限时持续处理任务。系统可拒绝或提前结束。早期系统和模拟器采用短时后台任务，最多 20 秒。未开启后台静音播放或定位保活。没有持续后台运行保证。
- 通过 `PKDisplayGeometry` 把识别点换算成当前横屏逻辑点，Poki 再做物理面板变换。分屏、锁屏、异常方向或几何不一致时不发送触摸。仅针对个人开发测试，不适合作为 App Store 公开发行能力。

## 构建与复核

在本目录执行。已保留 Xcode 工程，修改 `project.yml` 后才需重新生成。Swift Package 测试与离线工具可直接在 macOS 上运行。

```bash
swift test -j 1
swift run touch-replay /path/to/landscape.png
CHOOSE=1 LIVE_SIZE=1 swift run touch-replay /path/to/dialog-choice.png
LIVE_SIZE=1 swift run touch-replay /path/to/landscape.png
xcodegen generate --spec project.yml
bash Scripts/package.sh
```

设备构建脚本只生成 `build/BetterGITouch-unsigned.ipa`，不会安装、签名或上传。该包未签名时不能直接运行。开发时优先使用 Xcode 从源代码签名，以便系统准备开发者框架。

### 真实样本

本机八张样本为 2853×2007 的触屏截图，完整截图不入库。内置资源 [InnerScreen.json](Core/Resources/InnerScreen.json) 只含两个 12×12 和两个 16×16 的灰度控件块及相对布局。可用同一处理链重新测量。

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

离线工具显示的是当前处理图的像素位置，点击按相对位置映射到实际面板。内屏原图普通对白的建议落点约为 (1426, 1892)，黑幕约为 (1426, 1796)。9419、9420、9432 用于生成特征，其余图片用于回归测试和调节识别区域。样本数量不足以推算总体识别率。

触屏拾取另用 [IannTao/Paimon 的公开 Android 测试帧](https://github.com/IannTao/Paimon/tree/a283ce4d54c93b4e5f36770c7a1ce4e3b8d122b4/probe-core/tests/fixtures/pickup) 做过本地回放。没有复制其实现或把图片随 App 分发。用 `python3 Scripts/check_screens.py --pickup /path/to/pickup` 可重复检查。连续帧回放按文件名中的原始时间评估冷却策略，不含设备读屏、推理耗时或真实点击。

### 隔离模拟器

`TouchUITests` 驱动助手内三个原创示例，检查未标定时的禁用状态、普通拾取、剧情推进和分支停下。另有 `TouchProbe` 与 `TouchFixture`，只构建到模拟器。默认场景要求接收方收到两次实际点按。Duo 剧情场景要求四次普通推进、一次黑幕继续，并在分支处停下。基础操作场景使用原创的测试页面。工具只认专用测试应用的固定 Bundle ID。

```bash
xcodebuild test -scheme BetterGITouch -project BetterGITouch.xcodeproj \
  -destination "platform=iOS Simulator,id=$SIMULATOR_UDID" -parallel-testing-enabled NO -jobs 1
xcodebuild build -scheme TouchProbe -project BetterGITouch.xcodeproj \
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
```

请指定空白专用模拟器。带 --inner 或 --choice 时测试帧暂存在接收方的沙盒中，脚本完成后清理。运行独立基准测试时，桌面负例默认读取同级工程的 tests/fixtures，可通过 DESKTOP_FIXTURES 指定目录。系统版本、开发者框架加载及模拟器负载会影响实测结果。工程中 QA 目标不嵌入设备 App。

## 许可与边界

iPhone 原型采用 AGPL-3.0-only。见 [LICENSE](LICENSE) 和 [Poki 来源及本地改动](Vendor/Poki/NOTICE.md)。本地用户截图提取的 UI 特征只用于个人适配，原游戏素材权利归原权利人。对外分发前需另行核对素材权利和相应源代码义务。
