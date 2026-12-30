// 仅在本地使用用户传入的 Duo 单条普通选项原图，不写入截图，不连接设备。
import Foundation
import CoreGraphics
import ImageIO
import TouchCore
import UniformTypeIdentifiers

func render(_ image: CGImage, width: Int, height: Int, shift: Int = 0) throws -> CGImage {
    guard let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { throw TouchError.invalidImage }
    c.interpolationQuality = .high
    c.draw(image, in: CGRect(x: shift, y: shift, width: width, height: height))
    guard let output = c.makeImage() else { throw TouchError.invalidImage }
    return output
}

func jpeg(_ image: CGImage, _ quality: Double) throws -> Data {
    let bytes = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(bytes, UTType.jpeg.identifier as CFString, 1, nil)
    else { throw TouchError.invalidImage }
    CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
    guard CGImageDestinationFinalize(dest) else { throw TouchError.invalidImage }
    return bytes as Data
}

var settings = Settings()
settings.pickupEnabled = false
settings.choiceEnabled = true
settings.region = .chinaCloud

// 成对验证仅模拟决策时钟，不用测量的离线耗时代替手机上的截图时间。
func confirms(_ a: Analysis, _ b: Analysis, _ pixels: CGSize) throws -> Bool {
    let points = CGSize(width: pixels.width / 3, height: pixels.height / 3)
    let space = try TouchSpace(pixels: pixels, points: points, revision: 1)
    func stamp(_ time: Double) -> FrameStamp {
        FrameStamp(target: settings.region.rawValue, space: space, generation: 1, capturedAt: time)
    }
    var policy = SessionPolicy(settings: settings, armed: true)
    guard case .waiting = policy.consider(a, stamp: stamp(0), now: 0.05),
          case .tap(let target) = policy.consider(b, stamp: stamp(0.6), now: 0.65) else { return false }
    return target.kind == .choose
}

func verify(_ cases: [(String, Data)]) throws -> Bool {
    var chosen = 0, confirmed = 0, manualStops = 0
    var previous: Analysis?
    var manual = settings
    manual.choiceEnabled = false
    for (name, data) in cases {
        try autoreleasepool {
            let capture = try Detector.Capture(data)
            let analysis = try Detector.analyzeScreen(capture, settings: settings).analysis
            let inactive = try Detector.analyzeScreen(capture, settings: manual).analysis
            if inactive.action == nil && inactive.observation.hasDialogueAnchor &&
                inactive.reason == "有剧情选项，等待手动选择" { manualStops += 1 }
            if analysis.action?.kind == .choose && analysis.observation.markedOptions.count == 1 { chosen += 1 }
            if let previous, try confirms(previous, analysis, capture.pixels) { confirmed += 1 }
            previous = analysis
            let action = analysis.action
            let point = action?.point ?? .zero
            let label = analysis.observation.options.first
            print(name, action?.kind.rawValue ?? "skip", String(format: "%.4f %.4f", point.x, point.y),
                  label?.text ?? analysis.reason, Int((label?.confidence ?? 0) * 100))
            fflush(stdout)
        }
    }
    let n = cases.count
    print("RESULT choose \(chosen)/\(n) · pairs \(confirmed)/\(n-1) · manual \(manualStops)/\(n)")
    return chosen == n && confirmed == n - 1 && manualStops == n
}

guard CommandLine.arguments.count >= 2 else {
    print("用法 choice-bench <Duo 单条普通选项截图...>")
    exit(2)
}
var failed = false
for file in CommandLine.arguments.dropFirst() {
    let url = URL(fileURLWithPath: file)
    print("SAMPLE", url.lastPathComponent)
    let raw = try Data(contentsOf: url)
    let frame = try Detector.decode(raw)
    var cases = [("png", raw)]
    for q in [0.5, 0.45, 0.55, 0.7, 0.85, 0.35] {
        cases.append(("jpg\(q)", try jpeg(frame, q)))
    }
    for offset in [-4, -2, -1, 1, 2, 4] {
        let moved = try render(frame, width: frame.width, height: frame.height, shift: offset)
        cases.append(("shift\(offset)", try jpeg(moved, 0.5)))
    }
    if try !verify(cases) { failed = true }
    // 独立分组，确保两帧比较永远不会跨越分辨率变化。
    for (w, h) in [(2034, 1398), (1902, 1338), (1427, 1004)] {
        let image = try render(frame, width: w, height: h)
        let scaled = try [0.5, 0.85].map { ("\(w)×\(h)-\($0)", try jpeg(image, $0)) }
        if try !verify(scaled) { failed = true }
    }
}
if failed { exit(1) }
