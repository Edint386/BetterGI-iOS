// 对同一组实际内屏帧和压缩变体交错采样，避免只测第一轮模型预热时间。
import CoreGraphics
import ImageIO
import Foundation
import UniformTypeIdentifiers
import TouchCore

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let files = [9419, 9420, 9421, 9422, 9423, 9424, 9432]
var frames = [(Data, String, String)]()
for n in files {
    let data = try Data(contentsOf: folder.appendingPathComponent("IMG_\(n).PNG"))
    let image = try Detector.decode(data)
    let expected = n == 9419 || n == 9422 ? "hold" : (n == 9432 ? "intertitle" : "advance")
    frames.append((data, "png", expected))
    for q in [0.48, 0.82] {
        let raw = NSMutableData()
        let encoder = CGImageDestinationCreateWithData(raw, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(encoder, image, [kCGImageDestinationLossyCompressionQuality: q] as CFDictionary)
        guard CGImageDestinationFinalize(encoder) else { throw TouchError.invalidImage }
        frames.append((raw as Data, "jpeg", expected))
    }
}
var config = Settings()
config.pickupEnabled = false
config.choiceEnabled = false
let variants = [1138, 853, 569]
var results = [Int: [String: [Double]]]()
var misses = [Int: [Int]]()
for i in frames.indices {
    let (bytes, format, expected) = frames[i]
    for k in variants.indices {
        let s = variants[(i+k)%variants.count]
        try autoreleasepool {
            let begin = ProcessInfo.processInfo.systemUptime
            let input = try Detector.decode(bytes, maxPixels: s)
            let result = try Detector.analyze(input, settings: config)
            let latency = 1000 * (ProcessInfo.processInfo.systemUptime - begin)
            results[s, default: [:]][format, default: []].append(latency)
            let actual = result.action?.kind.rawValue ?? "hold"
            if actual != expected { misses[s, default: []].append(i) }
            if i / 3 == 0 && !result.reason.contains("选项") { misses[s, default: []].append(i) }
        }
    }
}
for s in variants {
    print(s, "异常帧下标", misses[s, default: []])
    for f in ["jpeg", "png"] {
        let times = results[s]![f]!.sorted()
        let median = (times[(times.count-1)/2] + times[times.count/2]) / 2
        print(s, f, "帧数", times.count, "中位数", String(format: "%.2f ms", median))
    }
}
