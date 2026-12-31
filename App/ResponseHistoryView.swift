import SwiftUI
import TouchCore

struct ResponseHistoryView: View {
    let history: ResponseHistory
    let frames: Int

    var body: some View {
        List {
            Section {
                LabeledContent("分析画面", value: "\(frames) 帧")
                LabeledContent("复用识别结果", value: "\(history.reusedFrames) 帧")
            } footer: {
                Text("画面和当前操作条件都未变化时，可以复用识别结果。每次触摸前仍检查前台应用、屏幕和画面时效。")
            }
            Section {
                ForEach(history.entries) { entry in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(entry.kind.title).font(.headline)
                            if entry.deliveryMS == nil {
                                Text("只观察").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 8)
                            Text("\(entry.totalMS) ms").monospacedDigit().fontWeight(.semibold)
                        }
                        GeometryReader { space in
                            let scale = space.size.width / CGFloat(max(1, entry.totalMS))
                            HStack(spacing: 0) {
                                Color.teal.frame(width: scale * CGFloat(entry.readMS))
                                Color.indigo.frame(width: scale * CGFloat(entry.analysisMS))
                                if let ms = entry.deliveryMS {
                                    Color.orange.frame(width: scale * CGFloat(ms))
                                }
                            }.clipShape(Capsule())
                        }
                        .frame(height: 7)
                        .accessibilityHidden(true)
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 14) { details(entry) }.fixedSize()
                            VStack(alignment: .leading, spacing: 6) { details(entry) }
                        }
                    }
                    .padding(.vertical, 6)
                    .accessibilityElement(children: .combine)
                }
            } header: {
                Text("最近 \(history.entries.count) 次 · 新的在前")
            } footer: {
                Text("只统计触发建议或操作的那一帧。包含读屏前检查和识别，实际点按还包含最终校验与触摸回执。多帧确认、点击间隔和游戏响应另计。最近 8 条仅在本轮保留。")
            }
        }
        .navigationTitle("耗时明细")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }

    @ViewBuilder
    private func details(_ entry: ResponseHistory.Entry) -> some View {
        part("读屏", entry.readMS, .teal)
        part(entry.reused ? "复用" : "识别", entry.analysisMS, .indigo)
        if let ms = entry.deliveryMS { part("校验与派发", ms, .orange) }
    }

    private func part(_ title: String, _ ms: Int, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7).accessibilityHidden(true)
            Text("\(title) \(ms) ms").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
    }
}
