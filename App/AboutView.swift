import SwiftUI

struct AboutView: View {
    var body: some View {
        List {
            Section {
                Text("BetterGI for iOS").font(.title2.bold())
                if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
                   let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String {
                    LabeledContent("版本", value: "\(version) (\(build))")
                }
                Text("独立开发的非官方 iPhone 触屏助手。与 BetterGI、Poki、米哈游和 HoYoverse 无官方关联。游戏商标和素材归各自权利人所有。")
            }
            Section {
                Text("功能参考 BetterGI。邀约路线与邀约、传送的识别特征来自 BetterGI 贡献者。普通掉落名称整理自 BetterGI.Assets.Other 1.0.33。控制组件基于 Poki 修改。")
                Link("BetterGI · GPLv3", destination: URL(string: "https://github.com/babalae/better-genshin-impact")!)
                Link("邀约资料来源", destination: URL(string: "https://github.com/babalae/better-genshin-impact/tree/68f4c8d51e4898b8a9ebb5a6f0c33b7ea49dcac4/BetterGenshinImpact/GameTask/AutoSkip/Assets")!)
                Link("拾取名单来源", destination: URL(string: "https://github.com/babalae/bettergi-libraries/blob/1cfb40f052134a0f0ac6b7261dcdb7e2d52c2388/BetterGI.Assets.Other/Assets/Config/Pick/default_pick_white_lists.json")!)
                Link("Poki · AGPL-3.0-only", destination: URL(string: "https://github.com/JosssphZhou/poki")!)
                Text("Poki © 2026 Joseph Zhou（周瑟夫）及贡献者。")
                document("Poki 修改说明", file: "NOTICE.md")
                Link("idevice · MIT", destination: URL(string: "https://github.com/jkcoxson/idevice/tree/89702099f4d7552f704f93b4526756abda319ceb")!)
                document("手机恢复组件许可", file: "Recovery-Licenses.txt")
                document("BetterGI 许可 · GPLv3", file: "GPL-3.0.txt")
                document("许可全文 · AGPL-3.0-only", file: "LICENSE")
            } header: {
                Text("开源与致谢")
            } footer: {
                Text("本软件不提供担保。可根据许可证条款使用、修改和再分发。游戏自动化存在误操作和账号处罚风险。")
            }
        }
        .navigationTitle("关于")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func document(_ title: String, file: String) -> some View {
        NavigationLink(title) {
            ScrollView {
                if let url = Bundle.main.url(forResource: file, withExtension: nil),
                   let text = try? String(contentsOf: url, encoding: .utf8) {
                    Text(verbatim: text).font(.footnote).textSelection(.enabled).padding()
                } else {
                    Text("无法读取 \(file)").padding()
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
        }
        .accessibilityIdentifier("license.\(file)")
    }
}
