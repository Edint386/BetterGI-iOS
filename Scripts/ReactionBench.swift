// Offline evaluation of one action on the first eligible frame. No taps are sent.
// Order: outer investigation, inner investigation, chest, mixed, loot, map list, waypoint, Katherine, negative.
import Foundation
import CoreGraphics
import TouchCore

let files = Array(CommandLine.arguments.dropFirst())
guard files.count == 9 else {
    print("reaction-bench outer inner 9452 9453 9454 9456 9457 guild other")
    exit(2)
}
let expected = ["investigate", "investigate", "chest", "chest", "pickup", "selectWaypoint",
                "teleport", "openExpedition", "skip"]
let names = ["outer", "inner", "chest", "mixed", "loot", "map", "waypoint", "guild", "non-game"]
var config = Settings()
config.region = .chinaCloud
config.choiceEnabled = true
config.basics.investigate = true
config.basics.chests = true
config.basics.mail = true
config.basics.teleport = true
config.basics.expeditions = true
config.basics.redispatch = true
config.basics.dismissRewards = true
config.resolvePickupDefaults()
let frames = try files.map { try Data(contentsOf: URL(fileURLWithPath: $0)) }
let baseline = ProcessInfo.processInfo.environment["BASELINE"] == "1"
let loops = 6
var failures = 0
for (index, data) in frames.enumerated() {
    let pixels = try Detector.Capture(data).pixels
    let s = config.active(armed: true, screen: pixels)
    let space = try TouchSpace(pixels: pixels, points: pixels, revision: 1)
    var latency = [Double]()
    var observed: Analysis?
    for n in 0...loops {
        try autoreleasepool {
            let start = ProcessInfo.processInfo.systemUptime
            let a = try Detector.analyzeScreen(data, settings: s).analysis
            let ms = (ProcessInfo.processInfo.systemUptime - start) * 1000
            if n > 0 { latency.append(ms) }
            observed = a
            let raw = a.action?.kind.rawValue ?? "skip"
            if raw != expected[index] && !(baseline && index == 7 && raw == "skip") { failures += 1 }
        }
    }
    var policy = SessionPolicy(settings: s, armed: true)
    let a = observed!
    var first = 0
    for frame in 1...3 {
        // A fresh observation every 250 ms is a model of the debounce only, not a device timing.
        let now = Double(frame) * 0.25
        let stamp = FrameStamp(target: s.region.rawValue, space: space, generation: 1, capturedAt: now - 0.015)
        if case .tap = policy.consider(a, stamp: stamp, now: now) { first = frame; break }
    }
    if (first == 0) != (a.action == nil) { failures += 1 }
    let times = latency.sorted()
    let label = a.action?.label ?? a.reason
    print(names[index], a.action?.kind.rawValue ?? "skip", "firstEligibleFrame", first, "medianMs",
          String(format: "%.1f", (times[2] + times[3]) / 2), label)
    fflush(stdout)
}
print("failures", failures)
if failures > 0 { exit(1) }
