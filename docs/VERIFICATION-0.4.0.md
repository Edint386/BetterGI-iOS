# BetterGI for iOS 0.4.0 · 设备准备与后台运行

构建 6 已从 0.3.0（构建 5）覆盖安装到 iPhone Duo。设备列表返回「BGI 手机版」和新版本，启动回执与约一分钟后的进程检查均通过。升级前后保存的游戏设置摘要一致。真机没有代为操作任何权限、定位或游戏。此前的剧情、自动拾取与地图验证见 [0.3.0 记录](VERIFICATION-0.3.0.md)。

## 引导

- [开发者环境](screens/040-ready.png) 检查当前进程能否加载开发者框架。失败时提示检查开发者模式、重启和 Xcode 设备准备。该结果不能单独证明系统已授予 UI 自动化权限。
- [UI 自动化](screens/040-verify.png) 由用户点按验证。在串行队列上调用与运行时相同的 `PKInProcess.prepare()`，检查返回结果后立即关闭测试会话。Poki 的可读性检查会查询系统界面树，并尝试预热截图。验证流程不会发送手势、保留截图或代填密码。若拒绝或失败，按提示手动重试。重新启动本轮时再次验证。
- [后台模式](screens/040-background.png) 默认选系统管理。持续运行必须主动选择。可做一次一秒的静音通道测试，该测试结束即释放，不会开始自动化。选择保留在本机。
- [定位辅助](screens/040-location.png) 默认关闭，开启开关后仍需点击申请按钮。系统要求先允许使用期间访问，再按需申请始终允许。如果 iOS 不再提供弹窗，可在系统设置中修改。只在本轮音频不可用、偏好明确开启且权限为始终允许时请求定位更新。保留系统定位指示，不读取、存储或上传坐标。音频恢复、授权撤销或本轮停止时关闭。
- 本次升级后首次打开会显示引导，选择进入助手或稍后设置后不再每次弹出。可在「设置 → 设备准备与后台运行」重新进入。未通过验证时仍可用截图预览。

## 对照 Poki 源码

核对的 [Poki 提交](https://github.com/JosssphZhou/poki/tree/4c3b0142964e7cf15f2a33d5f116831b3b387bfc) 与本地原生组件版本一致。

| 上游证据 | 移动端采用的做法 |
|---|---|
| [电脑已准备设备的三步引导](https://github.com/JosssphZhou/poki/blob/4c3b0142964e7cf15f2a33d5f116831b3b387bfc/native/ios-app/Poki/App/SetupState.swift#L143-L157) 和 [设置入口](https://github.com/JosssphZhou/poki/blob/4c3b0142964e7cf15f2a33d5f116831b3b387bfc/native/ios-app/Poki/Setup/SetupView.swift#L49-L58) | 已通过 Xcode 准备的手机只展示开发者环境、自动化与后台方式。提供系统设置入口，深链不可用时显示手动路径。没有复制 Poki 的自配对、VPN 和镜像下载流程。 |
| [上游 iPhone 指南](https://github.com/JosssphZhou/poki/blob/4c3b0142964e7cf15f2a33d5f116831b3b387bfc/docs/iphone-guide.md#L19) 和 [会话控制](https://github.com/JosssphZhou/poki/blob/4c3b0142964e7cf15f2a33d5f116831b3b387bfc/native/ios-app/Poki/Runtime/InProcessWDA.swift#L115-L150) | 上游区分 iOS 27 原生服务和早期 XCTest 路径。本项目沿用已集成的进程内组件，在前台验证，不依赖用户勾选“我已开启”。没有 UI 自动化设置项时可直接验证。系统密码只由 iOS 处理。 |
| [KeepAlive.swift](https://github.com/JosssphZhou/poki/blob/4c3b0142964e7cf15f2a33d5f116831b3b387bfc/native/ios-app/Poki/Runtime/KeepAlive.swift) | 单任务零采样缓冲循环，使用 playback 和 mixWithOthers。不申请麦克风或修改系统音量。处理耳机与蓝牙路由变化、音频中断结束、媒体服务重置。 |
| [BackgroundKeeper.swift](https://github.com/JosssphZhou/poki/blob/4c3b0142964e7cf15f2a33d5f116831b3b387bfc/native/ios-app/Poki/Runtime/BackgroundKeeper.swift) | 运行期间约每 5 秒核对引擎状态，失效时限制重启频率，通话中不抢占音频。定位由用户单独选择。未采用上游的显著位置变化监听、配对等待、屏幕历史和退出进程后恢复。 |
| [BackgroundRefresh.swift](https://github.com/JosssphZhou/poki/blob/4c3b0142964e7cf15f2a33d5f116831b3b387bfc/native/ios-app/Poki/Runtime/BackgroundRefresh.swift) | 按 Info.plist 注册刷新任务，申请最早 15 分钟后的机会，iOS 决定是否和何时调用。只检查现有会话，停止时取消请求。冷启动不会重新授权、读游戏或点按。 |
| [实时活动设置](https://github.com/JosssphZhou/poki/blob/4c3b0142964e7cf15f2a33d5f116831b3b387bfc/native/ios-app/Poki/Setup/SetupView.swift#L485-L520) | 新增本项目的 BetterGILive 扩展。持续运行时锁屏与灵动岛可显示任务模式、状态和停止按钮。停止指令必须对应当前会话。系统管理模式保留之前的系统任务卡片。 |

## 验证结果

| 检查 | 结果 |
|---|---|
| Swift 核心测试 | 62 项通过，包含中断、恢复、用户停止、定位授权组合和后台刷新条件。 |
| [Duo 模拟器界面测试](setup-ui-040.log) | 最终一轮 6 项全部通过。覆盖新手引导、跳过与重开、偏好持久化、静音通道试播、开启定位选项后仍需点授权，以及原有功能。 |
| [关闭定位辅助](audio-040.log) | 两次真实原生会话检查通过，人工发送音频中断通知，音频成功恢复，未请求定位。约 70 秒测试窗口内，模拟器系统设置在前台时记录到 28 次后台音频状态检查。停止后无保留资源。 |
| [模拟始终允许](location-040.log) | 仅为专用模拟器测试程序模拟始终授权。音频中断后启动定位辅助，音频恢复后立即停止，后台仍记录到 28 次音频状态检查。测试结束后清除模拟授权。 |
| [独立应用联调](session-040.log) | 不与 XCUITest 同时运行。验证并关闭临时会话，正式进入只观察模式，确认音频运行与实时活动创建；旧会话停止指令被忽略，当前会话停止指令释放了资源，未发出游戏点按。 |
| 设备包和真机 | 重新解压并严格校验主程序、实时活动扩展、描述文件、团队、证书和识别资源。使用同一开发团队分别签名主程序与扩展。设备上确认版本、启动及进程。 |

最初尝试在 XCUITest 控制界面的同时打开原生会话，系统应用查询超时并返回 `session_unreadable`。保留这个失败判断，改为界面测试检查按钮和状态，独立模拟器进程检查真实会话。另一次繁忙模拟器未响应功能开关点击，测试改为明确按住开关中心，最终完整复测通过。

**边界**　模拟器使用 iOS 27.2，真机为 iOS 27.2.1。没有在真机上试验长时间后台、通话、蓝牙切换、定位授权、系统刷新调度或从灵动岛实际点停止。实时活动验证调用的是同一停止指令。音频和后台定位可能增加耗电，系统仍可挂起或结束任务。相关后台用途与非公开开发者接口不宜直接用于 App Store 发行。维持后台执行不代表自动化授权永久有效。

本地签名包 的 SHA-256 为 `735a0dac35c46c6ff8b9484ee928ebccda16dc03369f9af0d15ffe3d57bcc3ce`。保留 0.3.0 签名包 及其源代码归档。
