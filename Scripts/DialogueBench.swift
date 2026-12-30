// 离线对比 0.1.0 与当前实现。Swift 只处理本地传入的帧，绝不调用设备接口。
import Foundation
import CoreGraphics
import ImageIO
import TouchCore
import UniformTypeIdentifiers

func load(_ n: Int) throws -> Data {
    let file = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("IMG_\(n).PNG")
    return try Data(contentsOf: file)
}

func variation(_ image: CGImage, shift: CGPoint = .zero, hideTip: Bool = false,
               hideList: Bool = false, hideEye: Bool = false,
               reveal: CGFloat = 1, compression: Double = 0.78) throws -> Data {
    let w = image.width, h = image.height
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.draw(image, in: CGRect(x: shift.x, y: shift.y, width: CGFloat(w), height: CGFloat(h)))
    ctx.setFillColor(gray: 0.12, alpha: 1)
    if hideTip { ctx.fill(CGRect(x: 1340, y: 0, width: 170, height: 125)) }
    if hideList { ctx.fill(CGRect(x: 325, y: h - 145, width: 145, height: 120)) }
    if hideEye { ctx.fill(CGRect(x: 490, y: h - 150, width: 138, height: 125)) }
    if reveal < 1 {
        ctx.fill(CGRect(x: CGFloat(w) * (0.19 + 0.61 * reveal), y: CGFloat(h) * 0.07,
                        width: CGFloat(w), height: CGFloat(h) * 0.098))
    }
    let data = NSMutableData()
    let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, [kCGImageDestinationLossyCompressionQuality: compression] as CFDictionary)
    guard CGImageDestinationFinalize(dest) else { throw TouchError.invalidImage }
    return data as Data
}

var settings = Settings()
settings.pickupEnabled = false
settings.choiceEnabled = true
var samples = [(String, Data, Bool)]()
let textImage = try Detector.decode(load(9420))
let branchImage = try Detector.decode(load(9419))
for n in [9420, 9421, 9423, 9424] {
    let image = try Detector.decode(load(n))
    samples.append(("original-\(n)", try load(n), true))
    samples.append(("jpeg-\(n)", try variation(image, compression: 0.48), true))
    samples.append(("no-tip-\(n)", try variation(image, hideTip: true), true))
    samples.append(("offset-\(n)", try variation(image, shift: .init(x: 12, y: -7)), true))
}
samples.append(("hidden-list", try variation(textImage, hideList: true), true))
samples.append(("no-eye", try variation(textImage, hideEye: true), false))
samples.append(("transition", try load(9422), false))
for name in ["dialog_scene", "login_gate", "pickup_prompt"] {
    let image = URL(fileURLWithPath: CommandLine.arguments[2]).appendingPathComponent(name + ".png")
    samples.append(("desktop-" + name, try Data(contentsOf: image), false))
}
let progressive = try (1...8).map { try variation(textImage, hideTip: true, reveal: CGFloat($0) / 9) }
let branches = try [-14, 0, 12].map { try variation(branchImage, shift: .init(x: $0, y: 2)) }

func inspect(_ bytes: Data, settings: Settings) throws -> Analysis {
    #if LEGACY
    let image = try Detector.decode(bytes, maxPixels: settings.livePixelLimit)
    return try Detector.analyze(image, settings: settings)
    #else
    return try Detector.analyzeScreen(bytes, settings: settings).analysis
    #endif
}

func stamp(_ time: Double) throws -> FrameStamp {
    let size = CGSize(width: 2853, height: 2007)
    return FrameStamp(target: settings.region.rawValue, space: try TouchSpace(pixels: size, points: size, revision: 0),
                      generation: 1, capturedAt: time)
}
func isAdvance(_ action: SessionPolicy.Result) -> Bool {
    if case .tap(let target) = action { return target.kind == .advance }
    return false
}
func runChecks() throws {
    var measured: [Double] = []
    var success = 0, negative = 0, falseAdvance = 0
    _ = try inspect(samples[0].1, settings: settings)
    for (name, data, expected) in samples {
        try autoreleasepool {
            let start = ProcessInfo.processInfo.systemUptime
            let result = try inspect(data, settings: settings)
            let ms = (ProcessInfo.processInfo.systemUptime - start) * 1000
            if name.hasPrefix("jpeg-") || name.hasPrefix("original-") { measured.append(ms) }
            let advance = result.action?.kind == .advance && result.observation.hasDialogueAnchor
            if expected && advance { success += 1 }
            if !expected { negative += 1; if advance { falseAdvance += 1 } }
            print(name, advance ? "advance" : "hold", String(format: "%.2fms", ms), result.reason)
        }
    }
    var manual = settings
    manual.choiceEnabled = false
    for bytes in branches {
        let decision = try inspect(bytes, settings: manual)
        negative += 1
        if decision.action != nil { falseAdvance += 1 }
        print("branch", decision.reason)
    }
    var policy = SessionPolicy(settings: settings, armed: true), events: [Int] = []
    for (index, data) in progressive.enumerated() {
        let result = try inspect(data, settings: settings)
        let t = Double(index) * 0.25
        if isAdvance(policy.consider(result, stamp: try stamp(t), now: t)) { events.append(index + 1) }
    }
    var first: [Int] = []
    for name in ["original-9420","original-9421","original-9423","original-9424"] {
        var gate = SessionPolicy(settings: settings, armed: true)
        let data = samples.first(where: { $0.0 == name })!.1
        let decision = try inspect(data, settings: settings)
        for i in 1...3 {
            let t = Double(i) * 0.25
            if isAdvance(gate.consider(decision, stamp: try stamp(t), now: t)) { first.append(i); break }
        }
    }
    let sorted = measured.sorted()
    let median = (sorted[3] + sorted[4]) / 2
    print("RESULT positive \(success)/\(samples.filter(\.2).count), unexpected \(falseAdvance)/\(negative), progressive \(events), first \(first), median \(String(format: "%.2f", median))ms")
    #if !LEGACY
    if success != samples.filter(\.2).count || falseAdvance != 0 || events.first != 1 || first != [1,1,1,1] { exit(1) }
    #endif
}
try runChecks()

#if !LEGACY
func checkBlackNarration() throws {
    let file = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("IMG_9432.PNG")
    guard FileManager.default.fileExists(atPath: file.path) else {
        print("跳过黑幕回放 · 未提供 9432")
        return
    }
    let original = try Data(contentsOf: file)
    let image = try Detector.decode(original)
    let width = image.width, height = image.height
    func obscured(body: Bool, prompt: Bool) throws -> Data {
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        ctx.setFillColor(gray: 0, alpha: 1)
        if body { ctx.fill(CGRect(x: 0, y: height/3, width: width, height: height/3)) }
        if prompt { ctx.fill(CGRect(x: width/3, y: 0, width: width/3, height: height/5)) }
        return try variation(ctx.makeImage()!, compression: 0.78)
    }
    let cases = [
        ("original", original, true),
        ("jpeg", try variation(image, compression: 0.45), true),
        ("shift", try variation(image, shift: CGPoint(x: -9, y: 8)), true),
        ("no-prompt", try obscured(body: false, prompt: true), false),
        ("no-body", try obscured(body: true, prompt: false), false),
        ("loading", try obscured(body: true, prompt: true), false)
    ]
    for (name, data, expected) in cases {
        let result = try inspect(data, settings: settings)
        let clicked = result.action?.kind == .intertitle
        print("INTERTITLE", name, result.reason, clicked)
        guard expected == clicked, expected || result.action == nil else { exit(1) }
    }
    var disabled = settings
    disabled.basics.intertitles = false
    guard try inspect(original, settings: disabled).action == nil else { exit(1) }
}
try checkBlackNarration()
#endif
