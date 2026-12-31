import CoreGraphics
// Offline screen tests. Never sends a touch. Transformations only live in memory.
import Foundation
import ImageIO
import TouchCore
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 5 else {
    print("用法 daily-bench 凯瑟琳菜单 非游戏画面 IMG_9454.PNG IMG_9453.PNG")
    exit(2)
}
let files = try CommandLine.arguments.dropFirst().map { try Data(contentsOf: URL(fileURLWithPath: $0)) }
let guild = try Detector.decode(files[0])
let loot = try Detector.decode(files[2])
let world = try Detector.decode(files[3])
let dailyRow = CGRect(x: 0.620, y: 0.285, width: 0.356, height: 0.063)
let lootArea = CGRect(x: 0.563, y: 0.404, width: 0.247, height: 0.187)
let marker = CGRect(x: 0.621, y: 0.287, width: 0.038, height: 0.057)
let dailyText = CGRect(x: 0.661, y: 0.29, width: 0.18, height: 0.052)

func change(
    _ source: CGImage, scale: CGSize? = nil, masks: [CGRect] = [], moved: Double? = nil,
    duplicate: Bool = false, desaturate: Bool = false, quality: Double = 0.5, shift: Double = 0
) throws -> Data {
    let initial = CGSize(width: source.width, height: source.height)
    let size = scale ?? initial
    let ctx = CGContext(
        data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
        space: desaturate ? CGColorSpaceCreateDeviceGray() : CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: desaturate ? 0 : CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.draw(source, in: CGRect(x: shift, y: -shift, width: size.width, height: size.height))
    func box(_ area: CGRect) -> CGRect {
        var rect = area.scaled(to: size)
        rect.origin.y = size.height - rect.maxY
        return rect
    }
    ctx.setFillColor(gray: 0.1, alpha: 1)
    for mask in masks { ctx.fill(box(mask)) }
    if let moved {
        if !duplicate { ctx.fill(box(dailyRow)) }
        ctx.draw(
            source.cropping(to: dailyRow.scaled(to: initial).integral)!, in: box(dailyRow.offsetBy(dx: 0, dy: moved)))
    }
    let bytes = NSMutableData()
    let dest = CGImageDestinationCreateWithData(bytes, UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(
        dest, ctx.makeImage()!, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
    guard CGImageDestinationFinalize(dest) else { throw TouchError.invalidImage }
    return bytes as Data
}

var errors = [String]()
var n = 0
func check(
    _ name: String, _ data: Data, _ s: Settings, _ expected: ActionKind? = nil,
    _ y: Double = 0.316, _ x: Double = 0.749
) throws {
    let frame = try Detector.Capture(data)
    let active = s.active(armed: true, screen: frame.pixels)
    let a: Analysis
    do { a = try Detector.analyzeScreen(frame, settings: active).analysis } catch let failure as TextRecognitionFailure
    {
        n += 1
        errors.append(name)
        print("FAIL", name, "TextRecognitionFailure", failure.code)
        return
    }
    let space = try TouchSpace(pixels: frame.pixels, points: frame.pixels, revision: 1)
    var policy = SessionPolicy(settings: active, armed: true)
    var hits = 0
    for t in [0.0, 0.25, 0.5] {
        let stamp = FrameStamp(target: active.region.rawValue, space: space, generation: 1, capturedAt: t)
        if case .tap(let action) = policy.consider(a, stamp: stamp, now: t + 0.03) {
            hits += 1
            policy.delivered(action, at: t + 0.05)
        }
    }
    let point = a.action?.point ?? .zero
    let ok =
        a.action?.kind == expected
        && (expected != .pickupAll || (hits == 1 && abs(point.y - y) < 0.007))
        && (expected == nil ? hits == 0 : abs(point.y - y) < 0.015 && abs(point.x - x) < 0.03 && hits >= 1)
    if !ok { errors.append(name) }
    n += 1
    print(
        ok ? "PASS" : "FAIL", name, a.action?.kind.rawValue ?? "skip", String(format: "%.3f %.3f", point.x, point.y),
        hits, a.reason)
    fflush(stdout)
}
var s = Settings()
s.region = .chinaCloud
s.tools.dailyReward = true
s.choiceEnabled = true
s.basics.expeditions = true
s.basics.chests = true
s.basics.teleport = true
s.basics.investigate = true
try check("priority", files[0], s, .daily)
s.basics.expeditions = false
s.dialogueEnabled = false
s.choiceEnabled = false
for size in [CGSize(width: 1280, height: 900), CGSize(width: 2853, height: 2007), CGSize(width: 2034, height: 1398)] {
    for (q, offset) in [(0.35, 0.0), (0.5, 0.0), (0.8, 0.0), (0.5, -3.0), (0.5, 3.0)] {
        try autoreleasepool {
            try check(
                "scaled-\(Int(size.width))-\(q)-\(offset)", change(guild, scale: size, quality: q, shift: offset), s,
                .daily)
        }
    }
}
for by in [-0.05, 0.07, 0.14, 0.21] {
    try check("moved-\(by)", change(guild, moved: by), s, .daily, 0.316 + by)
}
try check("duplicate", change(guild, moved: 0.14, duplicate: true), s)
try check("gray", change(guild, desaturate: true), s)
for (key, mask) in [
    ("no-icon", marker), ("no-text", dailyText), ("no-daily", dailyRow),
    ("no-name", CGRect(x: 0.455, y: 0.784, width: 0.09, height: 0.045)),
    ("no-eye", CGRect(x: 0.155, y: 0.01, width: 0.052, height: 0.085)),
] {
    try check(key, change(guild, masks: [mask]), s)
}
try check("non-game", files[1], s)
s.basics.pauseWords = ["每日"]
try check("pause", files[0], s)
s.basics.pauseWords = []
s.tools.dailyReward = false
s.basics.expeditions = true
try check("expedition-alone", files[0], s, .openExpedition, 0.456, 0.699)
s.basics.expeditions = false
s.dialogueEnabled = true
s.choiceEnabled = true
try check("all-off", files[0], s)
s.useBetterGIDrops = false
s.allowedItems = []
s.tools.lootMode = .exclude
try check("exclude", files[2], s, .pickup, 0.465, 0.668)
s.basics.excludedItems = ["流放者之杯"]
try check("exclude-first", files[2], s, .pickup, 0.533, 0.668)
s.basics.excludedItems.append("精锻用良矿")
s.tools.lootMode = .quick
try check("quick-excluded", files[2], s)
s.basics.excludedItems = []
try check("quick", files[2], s, .pickup, 0.465, 0.668)
s.basics.chests = false
s.basics.investigate = false
try check("quick-no-npc", files[3], s)
var batch = s
batch.tools.lootMode = .batch
try check("batch-original", files[2], batch, .pickupAll, 0.414, 0.668)
for width in [2853, 2034] {
    let size = CGSize(width: width, height: width == 2853 ? 2007 : 1398)
    for (q, shift) in [(0.35, 0.0), (0.5, 0.0), (0.80, 0.0), (0.5, 2.0), (0.5, -2.0)] {
        try autoreleasepool {
            let frame = try change(loot, scale: size, quality: q, shift: shift)
            try check("batch-\(width)-\(q)-\(shift)", frame, batch, .pickupAll, 0.414, 0.668)
        }
    }
}
batch.tools.pickupHeight = .near
try check("batch-near", files[2], batch, .pickupAll, 0.424, 0.668)
batch.tools.pickupHeight = .high
try check("batch-high", files[2], batch, .pickupAll, 0.400, 0.668)
batch.tools.pickupHeight = .normal
try check("batch-interactions", files[3], batch)
try check("batch-hud-missing", change(loot, masks: [CGRect(x:0,y:0,width:0.29,height:0.105)]), batch)
try check("batch-single", change(loot, masks: [CGRect(x:0.57,y:0.433,width:0.24,height:0.064)]), batch, .pickup, 0.533, 0.668)
batch.basics.excludedItems = ["流放者之杯"]
try check("batch-skip-first", files[2], batch, .pickup, 0.533, 0.668)
batch.basics.excludedItems = ["苹果"]
try check("batch-exclusions", files[2], batch, .pickup, 0.465, 0.668)
batch.basics.excludedItems = ["流放者之杯", "精锻用良矿"]
try check("batch-skip-both", files[2], batch)
let clean = try change(world, masks: [lootArea])
s.basics.mail = true
s.tools.openMail = true
try check("menu", clean, s, .openMenu, 0.044, 0.038)
s.tools.openMail = false
s.basics.battlePass = true
s.tools.openPass = true
try check("pass", clean, s, .openPass, 0.044, 0.754)
s.tools.openPass = false
s.tools.autoFood = true
s.tools.food = "甜甜花酿鸡"
s.tools.openBag = true
try check("bag", clean, s, .openBag, 0.044, 0.905)
s.tools.openBag = false
s.tools.autoFood = false
s.basics.chests = true
s.tools.walkToChest = true
try check("chest-in-reach", files[3], s, .chest, 0.465, 0.668)
try check("nearby-icon", clean, s, .walkChest, 0.807, 0.156)
try check("no-distance", change(world, masks: [lootArea, CGRect(x: 0.416, y: 0.444, width: 0.04, height: 0.021)]), s)
try check("no-stick", change(world, masks: [lootArea, CGRect(x: 0.10, y: 0.74, width: 0.11, height: 0.13)]), s)
try check(
    "no-chest-symbol", change(world, masks: [lootArea, CGRect(x: 0.413, y: 0.39, width: 0.05, height: 0.053)]), s)
try check("no-hud", change(world, masks: [CGRect(x: 0, y: 0, width: 0.30, height: 0.12), lootArea]), s)
print("RESULT daily \(n-errors.count)/\(n)")
if !errors.isEmpty {
    print(errors)
    exit(1)
}
