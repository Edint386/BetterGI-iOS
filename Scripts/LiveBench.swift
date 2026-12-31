// Run from the mobile repository. Inputs are provided locally, never added to the bundle.
import CoreGraphics
import Foundation
import ImageIO
import TouchCore
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 2 else {
    print("用法 live-bench 云原神截图目录")
    exit(2)
}
let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)

/// Re-encode the full-size screenshot once, before starting the timer. The iOS capture
/// service generally returns JPEG. The timed loop always decodes and analyzes a new frame.
func sample(_ file: String) throws -> Data {
    let source = try Detector.decode(Data(contentsOf: root.appendingPathComponent(file)))
    let output = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
        throw TouchError.invalidImage
    }
    CGImageDestinationAddImage(dest, source, [kCGImageDestinationLossyCompressionQuality: 0.5] as CFDictionary)
    guard CGImageDestinationFinalize(dest) else { throw TouchError.invalidImage }
    return output as Data
}

let outer = try sample("outer.png")
let inner = try sample("inner.png")
let mixed = try sample("IMG_9453.PNG")
let loot = try sample("IMG_9454.PNG")
let map = try sample("IMG_9456.PNG")
let waypoint = try sample("IMG_9457.PNG")
let menu = try sample("guild.jpg")
var basic = Settings()
basic.region = .chinaCloud
basic.basics.chests = true
basic.basics.investigate = true
basic.basics.expeditions = true
basic.basics.teleport = true
basic.basics.battlePass = true
basic.basics.mail = true
basic.basics.dismissRewards = true
basic.choiceEnabled = true

var extra = basic
extra.tools.extraInteractions = true
extra.tools.lootMode = .batch
extra.tools.claimAll = true
extra.tools.dailyReward = true
var daily = extra
daily.pickupEnabled = false
daily.dialogueEnabled = false
daily.basics.chests = false
daily.basics.investigate = false
daily.tools.extraInteractions = false
daily.basics.teleport = false

var hangout = basic
hangout.tools.hangout = true
hangout.tools.skipHangout = true
hangout.tools.routeWords = ["转动花瓶"]
var scenes: [(String, Data, Settings, ActionKind?)] = [
    ("basic-outer", outer, basic, .investigate), ("basic-inner", inner, basic, .investigate),
    ("basic-chest", mixed, basic, .chest), ("basic-pickup", loot, basic, .pickup),
    ("basic-map", map, basic, .selectWaypoint), ("basic-teleport", waypoint, basic, .teleport),
    ("extra-outer", outer, extra, .investigate), ("extra-inner", inner, extra, .investigate),
    ("extra-mixed", mixed, extra, .chest), ("extra-stack", loot, extra, .pickupAll),
    ("daily-world", loot, daily, nil), ("daily-map", map, daily, nil),
    ("daily-teleport", waypoint, daily, nil), ("daily-menu", menu, daily, .daily),
]
for id in [9420, 9421, 9423, 9424] {
    if FileManager.default.fileExists(atPath: root.appendingPathComponent("IMG_\(id).PNG").path) {
        let data = try sample("IMG_\(id).PNG")
        scenes.append(("hangout-\(id)", data, hangout, .advance))
    }
}
if FileManager.default.fileExists(atPath: root.appendingPathComponent("choice.png").path) {
    let single = try sample("choice.png")
    scenes.append(("hangout-match", single, hangout, .choose))
    hangout.basics.pauseWords = ["花瓶"]
    scenes.append(("hangout-paused", single, hangout, nil))
}
let repeats = 3
var failures = [String]()
for (key, data, s, expected) in scenes {
    var elapsed = [Double]()
    var ok = true
    for i in 0...repeats {
        try autoreleasepool {
            let t = ProcessInfo.processInfo.systemUptime
            let result = try Detector.analyzeScreen(data, settings: s).analysis
            let ms = 1000 * (ProcessInfo.processInfo.systemUptime - t)
            if i > 0 { elapsed.append(ms) }
            if result.action?.kind != expected { ok = false }
        }
    }
    if !ok { failures.append(key) }
    print(
        ok ? "PASS" : "FAIL", key, expected?.rawValue ?? "skip", String(format: "%.2f", elapsed.sorted()[repeats / 2]))
    fflush(stdout)
}
print("RESULT", scenes.count - failures.count, "/", scenes.count)
if !failures.isEmpty {
    print(failures)
    exit(1)
}
