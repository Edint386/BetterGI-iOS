import Foundation
@_spi(Replay) import TouchCore

var paths = Array(CommandLine.arguments.dropFirst())
if paths.first == "--make-inner" {
    guard paths.count == 4 else {
        print("用法 --make-inner <播放中带金色继续标记> <单条普通选项> <输出 JSON>")
        exit(2)
    }
    let play = try Detector.decode(Data(contentsOf: URL(fileURLWithPath: paths[1])))
    let branch = try Detector.decode(Data(contentsOf: URL(fileURLWithPath: paths[2])))
    guard play.width == 2853, play.height == 2007, branch.width == 2853, branch.height == 2007 else {
        throw TouchError.unsupportedAspect
    }
    let fields: [String: Any] = [
        "pixels": [2853, 2007], "headerVariants": [[85, 112], [76, 103]],
        "headerY": 18, "bubbleX": 366, "tip": [284, 386],
        "textRegion": [0.20, 0.837, 0.60, 0.078], "optionRegion": [0.615, 0.24, 0.365, 0.542],
        "advancePoint": [0.50, 0.943], "minHeaderScore": 0.8, "minBubbleScore": 0.8, "minTipScore": 0.76,
        "list": try Detector.measure(play, x: 85, y: 18, radius: 6),
        "eye": try Detector.measure(play, x: 112, y: 18, radius: 6),
        "bubble": try Detector.measure(branch, x: 366, y: 295, radius: 8),
        "diamond": try Detector.measure(play, x: 284, y: 386, radius: 8)
    ]
    try JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys])
        .write(to: URL(fileURLWithPath: paths[3]), options: .atomic)
    exit(0)
}
let pagesOnly = paths.first == "--pages"
if pagesOnly { paths.removeFirst() }
let measureOnly = paths.first == "--measure"
if measureOnly { paths.removeFirst() }
let liveSize = ProcessInfo.processInfo.environment["LIVE_SIZE"] == "1"
var anchor: CGPoint?
if paths.first == "--sequence" {
    guard paths.count >= 4, let x = Double(paths[1]), let y = Double(paths[2]) else {
        print("连续回放需要大世界图标的相对 x、y 坐标及截图")
        exit(2)
    }
    anchor = CGPoint(x: x, y: y)
    paths.removeFirst(3)
}
guard !paths.isEmpty else {
    print("用法 swift run touch-replay [--sequence x y] <横屏截图...>")
    exit(2)
}
var settings = Settings()
if ProcessInfo.processInfo.environment["CLOUD"] == "1" {
    settings.region = .chinaCloud
}
settings.choiceEnabled = ProcessInfo.processInfo.environment["CHOOSE"] == "1"
settings.dialogueEnabled = ProcessInfo.processInfo.environment["PICK_ONLY"] != "1"
if pagesOnly {
    settings.dialogueEnabled = false
    settings.pickupEnabled = false
    settings.basics.teleport = true
    settings.basics.mail = true
    settings.basics.battlePass = true
    settings.basics.expeditions = true
    settings.basics.redispatch = true
    settings.basics.dismissRewards = true
}
if ProcessInfo.processInfo.environment["WORLD_TOOLS"] == "1" {
    settings.basics.chests = ProcessInfo.processInfo.environment["NO_CHEST"] != "1"
    settings.basics.investigate = true
}
var failed = false
var policy: SessionPolicy?
var planned = 0
for (index, path) in paths.enumerated() {
    do {
        let url = URL(fileURLWithPath: path)
        let tick = Date()
        let bytes = try Data(contentsOf: url)
        let result: Analysis
        let size: CGSize
        if liveSize && !measureOnly && anchor == nil {
            let screen = try Detector.analyzeScreen(bytes, settings: settings)
            result = screen.analysis
            size = screen.pixels
        } else {
            let image = try Detector.decode(bytes, maxPixels: liveSize ? settings.livePixelLimit : 3200)
            if measureOnly {
                let m = try Detector.measurements(image)
                let line = m.sorted { $0.key < $1.key }.map { "\($0.key)=\(String(format: "%.3f", $0.value))" }.joined(separator: " ")
                print(url.lastPathComponent, line)
                continue
            }
            if let anchor, index == 0 {
                settings.anchors[.world] = try Anchor(role: .world, center: anchor, image: image)
                policy = SessionPolicy(settings: settings, armed: true)
            }
            result = try Detector.analyze(image, settings: settings)
            size = CGSize(width: image.width, height: image.height)
        }
        let ms = Int(Date().timeIntervalSince(tick) * 1000)
        let action = result.action.map {
            "\($0.kind.rawValue) \($0.label) @ \(Int($0.point.x * size.width)),\(Int($0.point.y * size.height))"
        } ?? "skip"
        var decision = result.reason
        if policy != nil {
            let space = try TouchSpace(pixels: size, points: size, revision: 1)
            // Paimon 帧名为单调时钟毫秒。未带时钟的截图顺序按每 0.5 秒一帧回放。
            let t = Double(url.lastPathComponent.prefix(while: \.isNumber)).map { $0 / 1000 } ?? Double(index) / 2
            let stamp = FrameStamp(target: settings.region.rawValue, space: space, generation: 1, capturedAt: t)
            switch policy!.consider(result, stamp: stamp, now: t) {
            case .waiting(let why): decision = why
            case .preview: decision = "预览"
            case .tap: planned += 1; decision = "拟点击（离线）"
            }
        }
        print("\(url.lastPathComponent) \(ms)ms \(action) · \(decision)")
        if ProcessInfo.processInfo.environment["DETAIL"] == "1" {
            let o = result.observation
            let groups = [o.items, o.header, o.dialogue, o.options, o.pageLabels, o.controls]
            for text in groups.joined() {
                print("  \(text.text) \(text.confidence) \(text.rect)")
            }
        }
    } catch {
        failed = true
        print("\(path): \(error.localizedDescription)")
    }
}
if anchor != nil { print("离线回放 \(paths.count) 帧，拟点击 \(planned) 次，未连接设备。") }
if failed { exit(1) }
