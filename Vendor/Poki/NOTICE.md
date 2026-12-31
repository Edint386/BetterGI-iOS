# Poki 组件

Copyright (c) 2026 Joseph Zhou (周瑟夫) and contributors.

BetterGI for iOS 是非官方独立项目。仅使用 Poki 的部分本机控制代码。应用名称、图标及界面由本项目另行提供，未使用 Poki 品牌美术。

来源为 [JosssphZhou/poki](https://github.com/JosssphZhou/poki/tree/4c3b0142964e7cf15f2a33d5f116831b3b387bfc/native/ios-app/Poki/Native)，锁定提交 4c3b0142964e7cf15f2a33d5f116831b3b387bfc。版权归原作者及贡献者，按 AGPL-3.0-only 分发。附带原许可 LICENSE。

2026-12-29 对 InProcess.h 和 InProcess.m 做了裁剪。移除设备解锁、独立试验会话和探测入口，公开上游已有的 frontBundleID 以便在触摸前重新核实前台。DuoDisplayMatch.h 和 RecoveredNative.h/.m 保持原样。

通过本地 Objective-C 桥为已授权的开发者设备提供本机会话。Apple 系统更新可能改变非公开接口。没有接入 Poki 的聊天、远程控制、账号、内置 VPN 或常驻服务。

2026-12-30 在 InProcess.m 中把截图时的显示变化按五处失败位置分别报告。原生屏幕校验和触摸授权条件保持不变。

2026-12-31 参考同一版本的 Runtime/KeepAlive.swift、BackgroundKeeper.swift 和 BackgroundRefresh.swift，在 App/SessionAudio.swift、App/SessionBackground.swift 中适配单任务静音混音、音频恢复、可选定位辅助和系统刷新。设备引导参考 Setup/SetupView.swift 及 App/SetupState.swift。只在用户启动的会话中使用，不跟踪移动或重启已结束的任务。应用与上述改动按 AGPL-3.0-only 提供。

2026-12-31 版本 0.5.0 的手机恢复功能改编自同一提交的 [native/launcher/src](https://github.com/JosssphZhou/poki/tree/4c3b0142964e7cf15f2a33d5f116831b3b387bfc/native/launcher/src) 中的 pair.rs、remote.rs、ddi.rs，参考 Loopback/RemotePairingPort.swift 和 Runtime/RustLauncher.swift。保留 [idevice-ddi-tss-transport.patch](https://github.com/JosssphZhou/poki/blob/4c3b0142964e7cf15f2a33d5f116831b3b387bfc/native/patches/idevice-ddi-tss-transport.patch)。这些改动和补丁按 AGPL-3.0-only 提供。仅接受在这台 iPhone 上经设置确认的本机配对，使用设备钥匙串和外部回环，主动操作结束后关闭连接。只校验和使用所有者导入的 Apple 开发者镜像，未使用第三方镜像下载器。

底层库为 [jkcoxson/idevice](https://github.com/jkcoxson/idevice/tree/89702099f4d7552f704f93b4526756abda319ceb)，Copyright 2026 Jackson Coxson，MIT。另附 apple-https.patch 将个性化请求限定为使用 HTTPS。原许可见 Vendor/DeviceRecovery/LICENSE.idevice，其余依赖及许可汇总见 Recovery-Licenses.txt。

2026-12-31 版本 0.5.1 对 InProcess.h 和 InProcess.m 增加限定目标 App 的全屏截图和点按接口。Duo 读屏时用原有的两次窗口检查核对前台应用，减少额外的窗口树读取。截图时间戳来自实际抓图请求，原生派发前同步检查游戏、屏幕、锁屏、画面时效与任务是否仍有效。未改动系统授权或解锁要求。以上变更按 AGPL-3.0-only 提供。
