# BetterGI 功能及资料来源

本项目是独立实现的 iPhone 触屏应用。BetterGI、Poki、米哈游和 HoYoverse 均未为本项目背书。没有把电脑端的键鼠操作直接发送到手机。

## 上游

- 从 0.6.0 起使用 [BetterGI.Assets.Other 名单目录](https://github.com/babalae/bettergi-libraries/tree/1cfb40f052134a0f0ac6b7261dcdb7e2d52c2388/BetterGI.Assets.Other/Assets/Config/Pick) 中的默认黑名单和单字易错规则。原文件分别为 `default_pick_black_lists.json`、`default_pick_fuzzy_white_lists.json`，原样保存到 `Core/Resources/BetterGIDeny.json`、`Core/Resources/BetterGIFuzzy.json`。数据权属和分发限制见下文。

- 2026-12-31，0.6.0 对照 [BetterGI 的 AutoSkip 资料](https://github.com/babalae/better-genshin-impact/tree/68f4c8d51e4898b8a9ebb5a6f0c33b7ea49dcac4/BetterGenshinImpact/GameTask/AutoSkip/Assets)。保留上游贡献者的 `hangout.json` 为 `Core/Resources/Hangouts.json`。将同目录 `1920x1080` 下的邀约选中、未选中和跳过标记转为小块灰度识别特征，见 `Scripts/RouteMarkers.swift` 和 `Core/Resources/HangoutMarkers.json`。上游软件许可为 [GPL-3.0](GPL-3.0.txt)。仅供识别，不作为游戏素材展示。
- 同一版的 `Core/Resources/DailyUI.json` 是用户提供的云·原神截图中的委托图标、纪行、背包、摇杆、宝箱标记及距离等小块识别特征，由 `Scripts/ExtractInteractions.swift` 提取。不包含整张截图或用户标识。

- [babalae/better-genshin-impact](https://github.com/babalae/better-genshin-impact/tree/abb0be2b72bcf02e14e561c3ba67a210393ada0a) 的版权归相应开发者和贡献者，许可见 [GPL-3.0.txt](GPL-3.0.txt)。此次开发对照 AutoPick 与 QuickTeleport 的选项筛选逻辑。Swift 实现按屏幕宽高比例定位，触摸前重新核验前台和画面。
- [QuickTeleportAssets](https://github.com/babalae/better-genshin-impact/blob/abb0be2b72bcf02e14e561c3ba67a210393ada0a/BetterGenshinImpact/GameTask/QuickTeleport/Assets/QuickTeleportAssets.cs) 列出 26 类图标。2026-12-30 将[此前核验过的 26 份模板](https://github.com/babalae/better-genshin-impact/tree/e0f81f16df75013624bdd382d69070a47fe33a5b/BetterGenshinImpact/GameTask/QuickTeleport/Assets/1920x1080) 转为各两种尺度的单通道相关性特征，写入 `Core/Resources/MapIcons.json`。这些特征不用于应用图标、产品界面或宣传。
- [BetterGI.Assets.Other 1.0.33](https://www.nuget.org/packages/BetterGI.Assets.Other/1.0.33) 的[白名单](https://github.com/babalae/bettergi-libraries/blob/1cfb40f052134a0f0ac6b7261dcdb7e2d52c2388/BetterGI.Assets.Other/Assets/Config/Pick/default_pick_white_lists.json) 由 huiyadanli 及贡献者维护。2026-12-30 提取 676 项物品名称、去重排序后生成 `Core/Resources/BetterGIDrops.json`。去除调查、五类宝箱、观景点、通用拾取提示，以及命中现有“晶石”保护词的异色结晶石。宝箱和调查由专用逻辑控制。
- `CloudWorld.json`、`CloudMap.json`、`CloudInteractions.json`、`Intertitle.json` 和 `InnerScreen.json` 中的界面特征取自用户提供的国服云·原神截图，仅包含识别所需的小块灰度值和定位参数。2026-12-31 版本 0.5.1 新增的特征可由 `Scripts/ExtractInteractions.swift` 从本机凯瑟琳菜单、掉落、地图样本重建，未包含完整画面或个人标识。

GNU GPL 或 AGPL 不自动授予游戏商标或游戏美术素材的使用权。检查的 bettergi-libraries 版本根目录未见单独的 LICENSE，[BetterGI.Assets.Other 1.0.33 的 NuGet 元数据](https://api.nuget.org/v3-flatcontainer/bettergi.assets.other/1.0.33/bettergi.assets.other.nuspec) 也未标明许可。向第三方分发拾取名单前，应单独确认数据授权。本仓库不直接分发上述三份名单。由 [准备脚本](../../Scripts/prepare_pickup_lists.py) 从固定版本获取并校验，或由构建者提供同一版本的上游文件。
