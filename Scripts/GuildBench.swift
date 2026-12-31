// Local regression suite. Only reads the nominated menu and negative example. Never writes images.
import CoreGraphics
import ImageIO
import Foundation
import TouchCore
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 3 else {
    print("guild-bench 凯瑟琳菜单 非游戏画面")
    exit(2)
}
let original = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
let other = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))
let image = try Detector.decode(original)
var config = Settings()
config.region = .chinaCloud
config.choiceEnabled = true
config.basics.expeditions = true
config.basics.redispatch = true
config.basics.mail = true
config.basics.teleport = true
config.basics.investigate = true
config.basics.chests = true
let row = CGRect(x: 0.62, y: 0.427, width: 0.34, height: 0.058)
let marker = CGRect(x: 0.625, y: 0.429, width: 0.036, height: 0.055)
let title = CGRect(x: 0.66, y: 0.431, width: 0.083, height: 0.051)
let name = CGRect(x: 0.452, y: 0.78, width: 0.092, height: 0.048)
let eye = CGRect(x: 0.155, y: 0.005, width: 0.056, height: 0.083)
let inner = CGSize(width: 2853, height: 2007)
let outer = CGSize(width: 2034, height: 1398)
let preview = CGSize(width: 1280, height: 900)
func variant(_ size: CGSize, quality: CGFloat = 0.5, shift: Int = 0,
             moved: CGFloat = 0, duplicate: Bool = false, cover: CGRect? = nil,
             monochrome: Bool = false) throws -> Data {
    let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                        bitsPerComponent: 8, bytesPerRow: 0,
                        space: monochrome ? CGColorSpaceCreateDeviceGray() : CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: monochrome ? CGImageAlphaInfo.none.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.draw(image, in: CGRect(x: shift, y: -shift, width: Int(size.width), height: Int(size.height)))
    ctx.setFillColor(gray: 0.11, alpha: 1)
    func flip(_ area: CGRect) -> CGRect {
        var result = area.scaled(to: size)
        result.origin.y = size.height - result.maxY
        return result
    }
    if moved != 0 {
        if !duplicate { ctx.fill(flip(row)) }
        let piece = image.cropping(to: row.scaled(to: preview).integral)!
        ctx.draw(piece, in: flip(row.offsetBy(dx: 0, dy: moved)))
    }
    if let cover { ctx.fill(flip(cover)) }
    let buffer = NSMutableData()
    let dest = CGImageDestinationCreateWithData(buffer, UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, [kCGImageDestinationLossyCompressionQuality:quality] as CFDictionary)
    guard CGImageDestinationFinalize(dest) else { throw TouchError.invalidImage }
    return buffer as Data
}

var failed = [String]()
var count = 0
func check(_ key: String, _ data: Data, expected: CGFloat? = nil, settings: Settings = config) throws {
    let frame = try Detector.Capture(data)
    let settings = settings.active(armed: true, screen: frame.pixels)
    let result: Analysis
    do {
        result = try Detector.analyzeScreen(frame, settings: settings).analysis
    } catch let error as TextRecognitionFailure {
        print("FAIL", key, "Vision", error.code)
        failed.append(key)
        count += 1
        return
    }
    let space = try TouchSpace(pixels: frame.pixels, points: frame.pixels, revision: 1)
    var policy = SessionPolicy(settings: settings, armed: true)
    var taps = 0
    for now in [0.0, 0.24, 0.48, 1.6, 1.9, 5.2, 5.4] {
        let stamp = FrameStamp(target: settings.region.rawValue, space: space, generation: 1, capturedAt: now)
        if case .tap(let action) = policy.consider(result, stamp: stamp, now: now + 0.02) {
            taps += 1
            policy.delivered(action, at: now + 0.05)
        }
    }
    let ok: Bool
    if let expected {
        let point = result.action?.point ?? .zero
        ok = result.action?.kind == .openExpedition && result.action?.label == "探索派遣" &&
            (0.66...0.74).contains(point.x) && abs(point.y - expected) < 0.014 &&
            taps == 1 && !policy.awaitingReward(at: 5.5)
    } else {
        ok = result.action == nil && taps == 0
    }
    print(ok ? "PASS" : "FAIL", key, result.action?.label ?? result.reason,
          "y", String(format: "%.3f", result.action?.point.y ?? 0), "taps", taps)
    fflush(stdout)
    if !ok { failed.append(key) }
    count += 1
}

try check("original", original, expected: 0.456)
for size in [inner, outer, preview] {
    for (quality, shift) in [(0.5,0),(0.35,0),(0.85,0),(0.5,-3),(0.5,3)] {
        try autoreleasepool {
            try check("\(Int(size.width))-\(quality)-\(shift)", variant(size, quality: quality, shift: shift), expected: 0.456)
        }
    }
}
for shift in [-0.07,0.07,0.14] {
    try check("moved-\(shift)",variant(inner,moved: shift),expected: 0.456 + shift)
}
for (key,mask) in [("name",name), ("icon",marker), ("text",title), ("eye",eye), ("row",row)] {
    try check("missing-\(key)",variant(inner,cover: mask))
}
try check("duplicate",variant(inner, moved: 0.07, duplicate: true))
try check("inactive",variant(inner, monochrome: true))
try check("non-game",other)
var s = config
s.basics.expeditions = false
try check("all-off",original,settings:s)
s = config
s.basics.enterExpeditions = false
try check("entry-off",original,settings:s)
s = config
s.basics.pauseWords = ["探索"]
try check("pause",original,settings:s)
s = config
s.dialogueEnabled = false
s.choiceEnabled = false
try check("independent",original,expected:0.456,settings:s)
print("RESULT guild \(count - failed.count)/\(count)")
if !failed.isEmpty { print(failed); exit(1) }
