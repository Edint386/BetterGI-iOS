# BetterGI for iOS

非官方的《原神》iPhone 触屏助手。画面识别和点按都在手机上完成，切到其他应用时暂停，回到全屏游戏后自动继续。

**0.7.0 · iOS 18+**　[使用与构建指南](docs/GUIDE.md) · [验证记录](docs/VERIFICATION.md)

## 项目缘起

我在 iPhone Duo 上跑 UI 自动化测试时，发现内屏没有显示测试水印。这个现象我只在 **iOS 27.2** 上确认过，更高版本是否也这样，我还不确定。

当时我就想，要不做个手机版的 BetterGI 玩玩？于是就有了这个项目。

## 主要功能

- **探索**　按名单拾取、自动调查、开宝箱、快速传送。选择「全拾取」后，助手会尝试点物品列表上方，剩余物品再逐件拾取。
- **剧情**　可手动看对白，只让助手处理选项。支持优先词、暂停词、金色选项、随机选择和邀约路线。
- **日常**　领取每日委托、邮件和纪行奖励，管理探索派遣，辅助手动烹饪。
- **实验功能**　[快速进出尘歌壶、上钩提竿和礼物图标领奖](docs/GUIDE.md#实验功能)。提竿和礼物需要先标记图标。

<details>
<summary>查看界面</summary>

<img src="docs/screens/061-pickup.png" width="210" alt="全拾取与点按高度设置"> <img src="docs/screens/060-hangout.png" width="210" alt="剧情与邀约路线设置"> <img src="docs/screens/060-daily.png" width="210" alt="日常与探索设置">

</details>

## 快速开始

1. 按[构建说明](docs/GUIDE.md#构建与复核)生成安装包，用自己的开发者证书签名并安装「BGI 手机版」。
2. 按首次引导开启开发者模式、验证 UI 自动化，在设置中选择游戏客户端。
3. 先选「只观察」，切到横屏游戏核对识别效果。确认无误后回到助手，停止观察并选择「开始点击」。

想知道响应慢在哪一步，可在首页[「本轮记录 → 耗时明细」](docs/GUIDE.md#排查识别和点按延迟)查看最近 8 次建议或操作的读屏、识别及触摸耗时。

从源码运行测试或使用 Xcode 前，在仓库根目录执行 `python3 Scripts/prepare_pickup_lists.py`，从固定版本的上游获取并校验拾取名单。`bash Scripts/package.sh` 会自动完成这一步。

目前主要适配国服云·原神中文触屏界面和 iPhone Duo 内外屏。其他机型或界面比例可能需要[截图标定](docs/GUIDE.md#使用步骤)。部分功能仅经过截图回放和模拟器测试。

> 本项目依赖 iOS 非公开开发者接口，系统更新可能影响使用。自动操作可能误触、消耗游戏物品或导致账号处罚。

## 许可与致谢

项目代码采用 [AGPL-3.0-only](LICENSE)。功能参考 [BetterGI](https://github.com/babalae/better-genshin-impact)，本机控制基于 [Poki](https://github.com/JosssphZhou/poki)。本项目与上述项目及游戏官方无隶属关系，商标与素材归各自权利人所有。

[识别数据来源](Vendor/BetterGI/NOTICE.md) · [Poki 修改说明](Vendor/Poki/NOTICE.md) · [第三方许可](Vendor/DeviceRecovery/Recovery-Licenses.txt)
