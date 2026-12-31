import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import TouchCore

struct CalibrationView: View {
    @EnvironmentObject var run: RunController
    @State private var photo: PhotosPickerItem?
    @State private var showFile = false
    @State private var image: CGImage?
    @State private var role = AnchorRole.world
    @State private var selection: CGPoint?
    @State private var preview: Analysis?
    @State private var note = ""
    @State private var processing = false
    @State private var generation = UUID()
    @State private var demo = false
    @State private var errorMessage: String?

    private var displayedSize: CGSize {
        guard let image, !demo else { return run.screenSize }
        return CGSize(width: image.width, height: image.height)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Picker("标记位置", selection: $role) {
                        ForEach(AnchorRole.allCases, id: \.self) { item in Text(item.title).tag(item) }
                    }.pickerStyle(.segmented)
                        .onChange(of: role) { _, _ in
                            selection = nil
                            if demo { loadDemo() }
                        }
                    VStack(alignment: .leading, spacing: 11) {
                        HStack {
                            Text(demo ? "模拟画面" : "横屏原图").font(.headline)
                            Spacer()
                            if !demo && run.settings.usesPreset(role, for: displayedSize) {
                                Label("已用 Duo 预设", systemImage: "checkmark.circle.fill")
                                    .font(.caption.weight(.medium)).foregroundStyle(Color.jade)
                            } else if !demo && run.settings.manualAnchor(role, for: displayedSize) != nil {
                                Label("已标定", systemImage: "checkmark.circle.fill")
                                    .font(.caption.weight(.medium)).foregroundStyle(Color.jade)
                            }
                        }
                        if let image {
                            ScreenshotBoard(image: image, role: role, selection: $selection, suggestion: preview?.action)
                            HStack {
                                Label("标记范围", systemImage: "rectangle.dashed").foregroundStyle(.orange)
                                Spacer()
                                Label("建议落点", systemImage: "plus.viewfinder").foregroundStyle(Color.jade)
                            }.font(.caption)
                        } else {
                            VStack(spacing: 12) {
                                Image(systemName: "photo.badge.plus").font(.system(size: 38, weight: .light))
                                Text("导入完整的横屏游戏截图").font(.subheadline)
                            }
                            .frame(maxWidth: .infinity, minHeight: 155)
                            .foregroundStyle(Color.jade)
                            .background(Color.jade.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
                        }
                        Text(preview?.observation.page == nil ? role.hint : "页面功能根据标题和按钮文字判断，无需标记。").font(.footnote).foregroundStyle(.secondary)
                        HStack {
                            PhotosPicker(selection: $photo, matching: .images) {
                                Label("选照片", systemImage: "photo")
                            }
                            Button { showFile = true } label: { Label("文件", systemImage: "folder") }
                            Spacer()
                            Button("载入示例") { loadDemo() }
                                .accessibilityIdentifier("loadSample")
                        }.font(.subheadline.weight(.medium)).buttonStyle(.bordered)
                    }.modifier(CardStyle())
                    if let image {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("识别预览").font(.headline)
                                Spacer()
                                if processing { ProgressView().controlSize(.small) }
                                Button("重新识别") { inspect(image) }.font(.footnote).disabled(processing)
                            }
                            if let preview, let action = preview.action {
                                Label(action.kind.title + " · " + action.label, systemImage: "scope")
                                    .foregroundStyle(Color.jade).font(.callout.weight(.semibold))
                                    .accessibilityIdentifier("suggestedAction")
                                Text("截图落点  \(Int(action.point.x * Double(image.width))) × \(Int(action.point.y * Double(image.height))) px")
                                    .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                            }
                            Text(note).font(.footnote).foregroundStyle(.secondary).accessibilityIdentifier("analysisNote")
                            if demo {
                                Text("示例仅供演练，不会写入真实标定。").font(.caption).foregroundStyle(.secondary)
                            }
                            if let selected = selection, preview?.observation.page == nil, !processing {
                                HStack {
                                    SelectedPatch(image: image, center: selected)
                                    Text("请确认框内是固定图标。").font(.caption)
                                    Spacer()
                                    Button(demo ? "试标记" : "保存标记") { save(selected, image: image) }
                                        .buttonStyle(.borderedProminent)
                                }
                            }
                        }.modifier(CardStyle())
                    }
                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.orange)
                    }
                    if !demo && run.settings.manualAnchor(role, for: displayedSize) != nil {
                        Button("清除该画幅的标记", role: .destructive) {
                            run.settings.removeAnchor(role, for: displayedSize)
                            if let image { inspect(image) }
                        }.frame(maxWidth: .infinity)
                    }
                    Text("只保存所选图标附近的一小块灰度像素。预览不会向手机发送点击。")
                        .font(.caption).foregroundStyle(.secondary)
                }.padding(18).frame(maxWidth: 700)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("截图标定")
            .fileImporter(isPresented: $showFile, allowedContentTypes: [.image]) { result in
                do {
                    let url = try result.get()
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    try load(Detector.decode(Data(contentsOf: url)), example: false)
                } catch { errorMessage = error.localizedDescription }
            }
            .onChange(of: photo) { _, item in
                guard let item else { return }
                Task {
                    do {
                        guard let data = try await item.loadTransferable(type: Data.self), photo == item else { return }
                        try load(Detector.decode(data), example: false)
                    } catch { errorMessage = error.localizedDescription }
                }
            }
        }
    }

    private func loadDemo() {
        do { try load(SampleScene.image(role), example: true) }
        catch { errorMessage = error.localizedDescription }
    }

    private func load(_ input: CGImage, example: Bool) throws {
        guard input.width > input.height else { throw TouchError.portrait }
        demo = example
        image = input
        selection = nil
        inspect(input)
    }

    private func save(_ point: CGPoint, image: CGImage) {
        do {
            let anchor = try TouchCore.Anchor(role: role, center: point, image: image)
            if !demo { run.settings.saveAnchor(anchor) }
            inspect(image, sampleAnchor: demo ? anchor : nil)
        } catch { errorMessage = error.localizedDescription }
    }

    private func inspect(_ image: CGImage, sampleAnchor: TouchCore.Anchor? = nil) {
        errorMessage = nil
        let id = UUID()
        generation = id
        processing = true
        note = "在本机识别中…"
        preview = nil
        var settings = run.settings
        if demo {
            settings = Settings()
            if let sampleAnchor { settings.anchors[role] = sampleAnchor }
        }
        let config = settings
        Task {
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try Detector.analyze(image, settings: config)
                }.value
                guard generation == id else { return }
                preview = result
                note = result.reason
            } catch {
                guard generation == id else { return }
                note = error.localizedDescription
            }
            processing = false
        }
    }
}

private struct ScreenshotBoard: View {
    let image: CGImage
    let role: AnchorRole
    @Binding var selection: CGPoint?
    let suggestion: Suggestion?

    var body: some View {
        Image(decorative: image, scale: 1)
            .resizable().aspectRatio(contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    let size = geo.size
                    let area = Layout.standard.area(role).scaled(to: size)
                    ZStack(alignment: .topLeading) {
                        Color.clear.contentShape(Rectangle())
                        Rectangle().stroke(.orange, style: StrokeStyle(lineWidth: 1.5, dash: [4, 2]))
                            .frame(width: area.width, height: area.height)
                            .position(area.middle)
                        if let suggestion {
                            let box = suggestion.rect.scaled(to: size)
                            RoundedRectangle(cornerRadius: 4).stroke(.mint, lineWidth: 1.5)
                                .frame(width: box.width + 6, height: box.height + 6).position(box.middle)
                            Image(systemName: "plus.circle.fill").font(.system(size: 17)).foregroundStyle(.white, .teal)
                                .position(x: size.width * suggestion.point.x, y: size.height * suggestion.point.y)
                        }
                        if let selection {
                            let edge = Layout.standard.anchorHeight * size.height
                            Rectangle().stroke(.yellow, lineWidth: 2).frame(width: edge, height: edge)
                                .position(x: selection.x * size.width, y: selection.y * size.height)
                        }
                    }
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { gesture in
                        if area.contains(gesture.location) {
                            selection = CGPoint(x: gesture.location.x / size.width, y: gesture.location.y / size.height)
                        }
                    })
                }
            }.clipShape(RoundedRectangle(cornerRadius: 10))
            .accessibilityElement().accessibilityLabel("截图标记区域").accessibilityIdentifier("imageBoard")
    }
}

private struct SelectedPatch: View {
    let image: CGImage
    let center: CGPoint

    var body: some View {
        let size = CGSize(width: image.width, height: image.height)
        let edge = Layout.standard.anchorHeight * size.height
        let area = CGRect(x: center.x * size.width - edge / 2, y: center.y * size.height - edge / 2, width: edge, height: edge)
        if let fragment = image.cropping(to: area) {
            Image(decorative: fragment, scale: 1).resizable().frame(width: 54, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }
}
