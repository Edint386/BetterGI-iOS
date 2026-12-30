# Poki 组件

来源为 [JosssphZhou/poki](https://github.com/JosssphZhou/poki/tree/4c3b0142964e7cf15f2a33d5f116831b3b387bfc/native/ios-app/Poki/Native)，锁定提交 4c3b0142964e7cf15f2a33d5f116831b3b387bfc。版权归原作者及贡献者，按 AGPL-3.0-only 分发。附带原许可 LICENSE。

2026-12-29 对 InProcess.h 和 InProcess.m 做了裁剪。移除设备解锁、独立试验会话和探测入口，公开上游已有的 frontBundleID 以便在触摸前重新核实前台。DuoDisplayMatch.h 和 RecoveredNative.h/.m 保持原样。

只通过本地 Objective-C 桥为已授权的开发者设备提供短会话。没有接入 Poki 的聊天、远程控制、账号、配对文件、VPN、开发者镜像下载或常驻服务。需要设备已经具备开发者框架。Apple 系统更新可能改变非公开接口。

2026-12-30 在 InProcess.m 中把截图时的显示变化按五处失败位置分别报告。原生屏幕校验和触摸授权条件保持不变。
