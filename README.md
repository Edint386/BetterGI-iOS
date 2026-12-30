# 触屏助手 · BetterGI Touch

当前版为 0.1.1（构建 2）。独立的 iPhone 原型，目标为 iOS 18 及以上的中文触屏界面。用 SwiftUI、Vision 和 Poki 的本地控制组件工作，不需要模型账号、推理服务、剪贴板、照片库全量访问或桌面端 Python 进程。首次使用建议先在「标定」页导入真实横屏截图。

[实测结果](docs/VERIFICATION.md) · [助手首页](docs/screens/duo-home.png) · [拾取预览](docs/screens/duo-pickup.png) · [剧情预览](docs/screens/duo-dialogue.png) · [分支暂停](docs/screens/duo-branch.png)

## 现在可以做什么

| 目标 | 识别依据 | 触摸规则 |
|---|---|---|
| 拾取 | 左上角大世界图标与中右侧物品文字，要求白名单全名匹配 | 点物品名字框中心。默认物品可在设置中增删。没有 F 键。 |
| 普通剧情 | Duo 内外屏通过左上角眼睛图标判断，先排查分支，空白过渡帧停下。其他比例使用手动标记和 Vision | 普通对白首帧有效即可在宽度 50%、高度 94.3% 处推进，最短间隔 400 毫秒。不等待底部菱形。 |
| 剧情分支 | 优先锁定气泡图案，识别同一行文字 | 默认停下。开启「选择普通对白」后，普通分支选最下方，遇到敏感词、标记或文字不完整时停下。 |
| 安全停止 | 目标应用标识、锁屏状态、会话代次、横屏方向、截图与逻辑点比例、画面年龄 | 拾取和分支连续复核两帧。重复目标有限次。切离游戏、回到助手或触摸结果不明时停止。 |

运行时先对已匹配的 Duo 画面生成最长边 1138 像素的图。选项开启并检测到气泡后，才从同一帧读取高清文字。

每轮的计数分别表示处理过的截图、建议动作和系统确认派发的触摸。物品实际入包和剧情实际推进还需在游戏中核对。防误触规则不能排除所有误判。使用第三方自动化可能导致账号处罚。

## 使用步骤

1. 打开 [BetterGITouch.xcodeproj](BetterGITouch.xcodeproj)，选择 **BetterGITouch** scheme。使用自己的开发者签名和可用 Bundle ID 安装。只需要运行本地算法时也可以使用模拟器。
2. 在「设置」选择实际游戏客户端。国服本地、云·原神、国际服本地和国际云版分别绑定独立的应用标识。不操作其他 App。云游戏可能压缩画面、改变按键比例或显示额外浮层，需要按自己的客户端复测。
3. 在「标定」导入一张完整的横屏游戏截图。可先用「载入示例」演练。点击橙色虚线内稳定的图标，参考放大视图，保存小块灰度特征。示例不会保存为正式标记。导入整图和实时屏幕留在本次处理内存中。
4. 打开「使用 Duo 内外屏剧情预设」。2853×2007 和 2034×1398 两种比例自动匹配「自动」和「播放中」位置。只有普通对白时，可直接关闭拾取和选择普通对白。其他比例请标记剧情中的隐藏界面图标，选择分支时还要标记气泡。大世界请点左上角固定菜单图标，避免选到地图或角色。改变窗口、缩放、开合形态或服务端客户端后应重新检查。
5. 保持原神已经进入游戏。点「只观察」。首次加载文字识别时留在助手页面，按系统提示允许自动化。看到切换提示后，在 15 秒内切换到游戏。回到助手核对本轮记录。返回助手会自动终止本轮。首页保留本轮的平均读屏、识别、触摸回执耗时及丢弃的过期帧数。读屏耗时包含前台检查。
6. 确认预览位置正确后，再按「开始点击」并确认。只在游戏横屏且匹配标记时操作。尚未完成标定的功能在本轮暂停。关闭拾取可只跑剧情。关闭普通对白选择可在分支处手动决定。不要在充值、抽取、商店或提交物品页面运行。

## Poki 可行性

核对了 [JosssphZhou/poki](https://github.com/JosssphZhou/poki/tree/4c3b0142964e7cf15f2a33d5f116831b3b387bfc) 的原生控制路径、Swift 包装、iPhone 指南和构建配置。手机应用内无法仅靠 SwiftUI 公开接口点按其他 App。Poki 的本地实现依赖系统开发者框架及用户授权的 UI 自动化会话。它可以取得截图、前台标识、屏幕几何和一次触摸的回执，适合低频的拾取与剧情点击。短时原型具备工程可行性。设备安装、开发者服务可用性、后台执行时间和实际游戏接受度仍需逐台确认。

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

本机六张样本为 2853×2007 的触屏截图，完整截图不入库。内置资源 [InnerScreen.json](Core/Resources/InnerScreen.json) 只含两个 12×12 和两个 16×16 的灰度控件块及相对布局。可用同一处理链重新测量。

```bash
swift run touch-replay --measure /path/to/IMG_9419.PNG
swift run touch-replay --make-inner /path/to/IMG_9420.PNG /path/to/IMG_9419.PNG /tmp/InnerScreen.json
python3 Scripts/check_screens.py --inner /path/to/inner-screenshots
bash Scripts/benchmark_dialogue.sh /path/to/inner-screenshots
```

| 原图 | 预期行为 |
|---|---|
| IMG_9419 | 遇到选项停下。开启普通分支后识别“先跟着娜斯佳走吧。”，建议落点约 (2151, 1484)。 |
| IMG_9420、9421 | 同一句台词在「播放中」与「自动」状态下均应能识别。 |
| IMG_9422 | 字幕消失，等待下一帧。 |
| IMG_9423、9424 | 不同画面背景，均为普通对白。 |

离线工具显示的是当前处理图的像素位置，点击按相对位置映射到实际面板。内屏原图普通对白的建议落点约为 (1426, 1892)，按实际屏幕比例转换。9419、9420 用于生成特征，其余四张用作同一组场景的额外检查。这不是独立大样本准确率评估。

触屏拾取另用 [IannTao/Paimon 的公开 Android 测试帧](https://github.com/IannTao/Paimon/tree/a283ce4d54c93b4e5f36770c7a1ce4e3b8d122b4/probe-core/tests/fixtures/pickup) 做过本地回放。没有复制其实现或把图片随 App 分发。用 `python3 Scripts/check_screens.py --pickup /path/to/pickup` 可重复检查。连续帧回放按文件名中的原始时间评估冷却策略，不含设备读屏、推理耗时或真实点击。

### 隔离模拟器

`TouchUITests` 驱动助手内三个原创示例，检查未标定时的禁用状态、普通拾取、剧情推进和分支停下。另有 `TouchProbe` 与 `TouchFixture`，只构建到模拟器。默认场景要求接收方收到两次实际点按。Duo 剧情场景要求点中四次，进入分支后连续两帧没有多点。工具只认专用测试应用的固定 Bundle ID。

```bash
xcodebuild test -scheme BetterGITouch -project BetterGITouch.xcodeproj \
  -destination "platform=iOS Simulator,id=$SIMULATOR_UDID" -parallel-testing-enabled NO -jobs 1
xcodebuild build -scheme TouchProbe -project BetterGITouch.xcodeproj \
  -destination "platform=iOS Simulator,id=$SIMULATOR_UDID" -configuration Debug \
  -derivedDataPath build/QA -jobs 1
python3 Scripts/probe.py "$SIMULATOR_UDID" build/QA/Build/Products/Debug-iphonesimulator
# 在专用 Duo 模拟器上，用上述内屏截图复核四次普通推进并在分支停下
python3 Scripts/probe.py "$SIMULATOR_UDID" build/QA/Build/Products/Debug-iphonesimulator --inner /path/to/inner-screenshots
```

请指定空白专用模拟器。带 --inner 时测试帧暂存在接收方的沙盒中，脚本完成后清理。运行独立基准测试时，桌面负例默认读取同级工程的 tests/fixtures，可通过 DESKTOP_FIXTURES 指定目录。系统版本、开发者框架加载及模拟器负载会影响实测结果。工程中 QA 目标不嵌入设备 App。

## 许可与边界

iPhone 原型采用 AGPL-3.0-only。见 [LICENSE](LICENSE) 和 [Poki 来源及本地改动](Vendor/Poki/NOTICE.md)。本地用户截图提取的 UI 特征只用于个人适配，原游戏素材权利归原权利人。对外分发前需另行核对素材权利和相应源代码义务。
