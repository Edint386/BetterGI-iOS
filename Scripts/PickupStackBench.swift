import CoreGraphics
import CoreText
import Foundation
import ImageIO
import TouchCore
import UniformTypeIdentifiers

// Build controlled in-memory two-to-six-row layouts from one supplied screenshot.
// No gameplay, saved output images or device connection.
guard CommandLine.arguments.count == 3 else {
    print("用法 pickup-stack-bench IMG_9454.PNG IMG_9453.PNG")
    exit(2)
}
let src = try Detector.decode(Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
let interactions = try Detector.decode(Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2])))
let initial = CGSize(width: src.width, height: src.height)
let w = 1707
let h = 1200
let size = CGSize(width: w, height: h)
let orig = CGRect(x: 0, y: 0, width: w, height: h)
func fixture(_ count: Int, other: Bool = false, mixed: Bool = false, hideCaption: Bool = false) throws -> Data {
    let c = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    c.interpolationQuality = .high
    c.draw(src, in: orig)
    func area(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> CGRect {
        CGRect(x: x, y: 1 - y - height, width: width, height: height).scaled(to: size)
    }
    c.setFillColor(red: 0.13, green: 0.185, blue: 0.25, alpha: 1)
    c.fill(area(0.564, 0.293, 0.245, 0.413))
    for i in 0..<count {
        let odd = i % 2 == 0
        let y = 0.5 + 0.068 * (Double(i) - Double(count - 1) * 0.5)
        let slice = CGRect(x: 0.564, y: (odd ? 0.465 : 0.533) - 0.032, width: 0.245, height: 0.064)
        if mixed && (i == 0 || i == count - 1) {
            let sz = CGSize(width: interactions.width, height: interactions.height)
            c.draw(interactions.cropping(to: slice.scaled(to: sz).integral)!, in: area(0.564, y - 0.032, 0.245, 0.064))
            if hideCaption {
                c.setFillColor(gray: 0.1, alpha: 1)
                c.fill(area(0.618, y - 0.025, 0.170, 0.050))
            }
            continue
        }
        c.draw(src.cropping(to: slice.scaled(to: initial).integral)!, in: area(0.564, y - 0.032, 0.245, 0.064))
        if other {
            c.setFillColor(red: 0.12, green: 0.16, blue: 0.22, alpha: 1)
            c.fill(area(0.618, y - 0.020, 0.161, 0.040))
            let color =
                odd
                ? CGColor(red: 0.26, green: 0.94, blue: 0.98, alpha: 1)
                : CGColor(red: 0.72, green: 0.97, blue: 0.25, alpha: 1)
            let str = NSAttributedString(
                string: odd ? "流浪者的茶杯" : "冒险家的花朵",
                attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName(
                        "PingFangSC-Semibold" as CFString, 31, nil),
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
                ])
            let line = CTLineCreateWithAttributedString(str)
            let bound = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            c.textPosition = CGPoint(x: 0.622 * Double(w) - bound.minX, y: (1 - y) * Double(h) - bound.midY)
            CTLineDraw(line, c)
        }
    }
    let out = NSMutableData()
    let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, c.makeImage()!, [kCGImageDestinationLossyCompressionQuality: 0.50] as CFDictionary)
    CGImageDestinationFinalize(dest)
    return out as Data
}

var settings = Settings()
settings.region = .chinaCloud
settings.tools.lootMode = .batch
let space = try TouchSpace(pixels: size, points: size, revision: 1)
var failures = 0
for alternate in [false, true] {
    for count in 2...6 {
        try autoreleasepool {
            let data = try fixture(count, other: alternate)
            let result = try Detector.analyzeScreen(data, settings: settings).analysis
            let start = 0.5 - 0.034 * Double(count - 1)
            let pos = result.action?.point ?? .zero
            var policy = SessionPolicy(settings: settings, armed: true)
            var taps = [Int]()
            for frame in 1...3 {
                let t = Double(frame) * 0.24
                let stamp = FrameStamp(target: settings.region.rawValue, space: space, generation: 1, capturedAt: t)
                if case .tap(let a) = policy.consider(result, stamp: stamp, now: t + 0.02) {
                    taps.append(frame)
                    policy.delivered(a, at: t + 0.05)
                }
            }
            let ok =
                result.action?.kind == .pickupAll && result.observation.items.count == count
                && abs(pos.y - (start - 0.051)) < 0.009 && (0.63...0.72).contains(pos.x)
                && taps == (alternate ? [2] : [1])
            if !ok { failures += 1 }
            print(
                ok ? "PASS" : "FAIL", count, alternate ? "colored" : "named", String(format: "%.3f %.3f", pos.x, pos.y),
                "taps", taps)
        }
    }
}
// The two inner rows still look exactly like a valid centered two-item stack.
// The chest and search icons at the edges must veto the group tap even without text.
for hidden in [false,true] {
    let data = try fixture(4, mixed:true, hideCaption:hidden)
    let result = try Detector.analyzeScreen(data, settings:settings).analysis
    let ok = result.action?.kind == .pickup && abs((result.action?.point.y ?? 0) - 0.466) < 0.010
    if !ok { failures += 1 }
    print(ok ? "PASS" : "FAIL", "mixed interactions", hidden ? "icons only" : "with captions",result.reason)
}
print("RESULT stacks", 12 - failures, "/ 12")
if failures > 0 { exit(1) }
