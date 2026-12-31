// 只处理本机提供的云·原神画面，不发起设备触摸。样本路径顺序见 README。
import CoreGraphics
import Foundation
import ImageIO
import TouchCore
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 8 else {
    print("用法 field-bench 外屏调查 内屏调查 9452 9453 9454 9456 9457")
    exit(2)
}

func jpeg(_ image: CGImage, shift: Int = 0, quality: Double = 0.5,
          masked: [CGRect] = [], extraText: Bool = false) throws -> Data {
    let w = image.width, h = image.height
    let size = CGSize(width: w, height: h)
    let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.draw(image, in: CGRect(x: shift, y: -shift, width: w, height: h))
    context.setFillColor(gray: 0.09, alpha: 1)
    for area in masked {
        var box = area.scaled(to: size)
        box.origin.y = size.height - box.maxY
        context.fill(box)
    }
    if extraText {
        // 重复一个字，确认“调查”作为较长短语的开头时不会点。
        let src = CGRect(x: 0.621, y: 0.483, width: 0.020, height: 0.034).scaled(to: size).integral
        context.draw(image.cropping(to: src)!, in: src.offsetBy(dx: 0.038 * size.width, dy: 0))
    }
    let buffer = NSMutableData()
    let dest = CGImageDestinationCreateWithData(buffer, UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, context.makeImage()!, [kCGImageDestinationLossyCompressionQuality:quality] as CFDictionary)
    guard CGImageDestinationFinalize(dest) else { throw TouchError.invalidImage }
    return buffer as Data
}

var config = Settings()
config.region = .chinaCloud
config.choiceEnabled = true
config.basics.chests = true
config.basics.investigate = true
config.basics.teleport = true
config.basics.mail = true
config.basics.expeditions = true
config.basics.redispatch = true
config.basics.dismissRewards = true
let actions: [(String, ActionKind, String, CGFloat, CGFloat)] = [
    ("outer", .investigate, "调查", 0.64, 0.5),
    ("inner", .investigate, "调查", 0.64, 0.5),
    ("chest", .chest, "普通的宝箱", 0.668, 0.5),
    ("mixed", .chest, "普通的宝箱", 0.668, 0.465),
    ("loot", .pickup, "流放者之杯", 0.668, 0.465),
    ("list", .selectWaypoint, "七天神像", 0.713, 0.673),
    ("panel", .teleport, "传送", 0.85, 0.932)
]
let input = try CommandLine.arguments.dropFirst().map { try Data(contentsOf: URL(fileURLWithPath: $0)) }
var good = 0, pairs = 0, checks = 0, manual = 0
var failures = [String]()
func read(_ data: Data, _ settings: Settings) throws -> Analysis {
    let frame = try Detector.Capture(data)
    let active = settings.active(armed: true, screen: frame.pixels)
    return try Detector.analyzeScreen(frame, settings: active).analysis
}
func checkPair(_ a: Analysis, _ b: Analysis, _ s: Settings, size: CGSize) throws -> Bool {
    var policy = SessionPolicy(settings: s.active(armed: true, screen: size), armed: true)
    let space = try TouchSpace(pixels: size, points: size, revision: 1)
    func stamp(_ time: Double) -> FrameStamp {
        FrameStamp(target: s.region.rawValue, space: space, generation: 1, capturedAt: time)
    }
    let first = policy.consider(a, stamp: stamp(0), now: 0.04)
    if case .tap(let action) = first {
        // 注册强证据首帧点击后，邻近新帧不能重复派发。
        guard action == a.action, action.kind != .selectWaypoint,
              case .waiting = policy.consider(b, stamp: stamp(0.12), now: 0.16) else { return false }
        return true
    }
    guard case .waiting = first,
          case .tap(let action) = policy.consider(b, stamp: stamp(0.55), now: 0.59) else { return false }
    return action == b.action
}
func check(_ name: String, _ bytes: Data, _ s: Settings,
           _ kind: ActionKind? = nil, _ label: String = "", _ y: CGFloat = 0) throws {
    let r = try read(bytes, s)
    let ok = kind == nil ? r.action == nil : r.action?.kind == kind && r.action?.label == label &&
        abs((r.action?.point.y ?? 0) - y) < 0.018
    if ok { checks += 1 } else { failures.append(name) }
    print(ok ? "PASS" : "FAIL", name, r.action?.label ?? r.reason)
    fflush(stdout)
}

for (i, sample) in actions.enumerated() {
    try autoreleasepool {
        let image = try Detector.decode(input[i])
        let size = CGSize(width: image.width, height: image.height)
        if i < 5 {
            var marked = config
            marked.saveAnchor(try Anchor(role:.world,center:CGPoint(x:0.038,y:0.044),image:image))
            for bytes in [input[i], try jpeg(image)] {
                let found = try read(bytes,marked)
                let sign = FrameStamp(target:marked.region.rawValue,
                                      space:try TouchSpace(pixels:size,points:size,revision:1),
                                      generation:1,capturedAt:1)
                var policy = SessionPolicy(settings:marked.active(armed:true,screen:size),armed:true)
                guard found.action?.kind == sample.1, found.action?.label.hasPrefix(sample.2) == true,
                      case .waiting = policy.consider(found,stamp:sign,now:1),
                      try checkPair(found,found,marked,size:size)
                else { failures.append("manual-"+sample.0); continue }
                manual += 1
            }
        }
        let variants = [("png",input[i]), ("jpeg",try jpeg(image)), ("low",try jpeg(image,quality:0.35)),
                        ("left",try jpeg(image,shift:-3)), ("right",try jpeg(image,shift:3))]
        var previous: Analysis?
        for (name, bytes) in variants {
            let r = try read(bytes,config)
            let p = r.action?.point ?? .zero
            let ok = r.action?.kind == sample.1 && (r.action?.label.hasPrefix(sample.2) ?? false) &&
                abs(p.x - sample.3) < 0.030 && abs(p.y - sample.4) < 0.018
            if ok { good += 1 } else { failures.append(sample.0 + "-" + name) }
            if let previous {
                if try checkPair(previous, r, config, size: size) { pairs += 1 }
                else { failures.append(sample.0 + "-pair-" + name) }
            }
            previous = r
            print(ok ? "PASS" : "FAIL", sample.0, name, r.action?.kind.rawValue ?? "none",
                  r.action?.label ?? r.reason, Int(p.x * size.width), Int(p.y * size.height))
            fflush(stdout)
        }
    }
}
let hideMenu = CGRect(x:0.005, y:0.003, width:0.063, height:0.090)
let hideHUD = CGRect(x:0.15, y:0, width:0.056, height:0.088)
let hideIcon = CGRect(x:0.575, y:0.403, width:0.043, height:0.187)
let hideNames = CGRect(x:0.619, y:0.40, width:0.19, height:0.2)
for i in 0...4 {
    try autoreleasepool {
        let image = try Detector.decode(input[i])
        for (key,mask) in [("menu",hideMenu),("hud",hideHUD),("icon",hideIcon),("text",hideNames)] {
            try check("\(actions[i].0)-no-\(key)",jpeg(image,masked:[mask]),config)
        }
    }
}
try check("longer-phrase", jpeg(Detector.decode(input[1]),extraText:true),config)
var s = config
s.basics.chests = false
try check("skip-chest",input[2],s)
try check("second-row",input[3],s,.investigate,"调查",0.533)
s.basics.investigate = false
try check("world-off",input[3],s)
s = config
s.basics.excludedItems = ["流放者之杯"]
try check("skip-cup",input[4],s,.pickup,"精锻用良矿",0.533)
s.basics.excludedItems.append("精锻用良矿")
try check("skip-both",input[4],s)
s = config
s.useBetterGIDrops = false
try check("personal-only",input[4],s)
s = config
s.pickupEnabled = false
try check("pickup-off",input[4],s)
s = config
s.basics.selectTeleportPoint = false
try check("list-off",input[5],s)
try check("detail-only",input[6],s,.teleport,"传送",0.932)
s.basics.teleport = false
try check("teleport-off",input[6],s)
for (n,i,box) in [
    ("no-statue-row",5,CGRect(x:0.61,y:0.634,width:0.32,height:0.070)),
    ("no-statue-icon",5,CGRect(x:0.619,y:0.64,width:0.041,height:0.064)),
    ("no-statue-label",5,CGRect(x:0.661,y:0.64,width:0.313,height:0.064)),
    ("no-title",6,CGRect(x:0.68,y:0,width:0.32,height:0.094)),
    ("no-go",6,CGRect(x:0.8,y:0.90,width:0.16,height:0.065)),
    ("no-pin",6,CGRect(x:0.68,y:0.89,width:0.06,height:0.078))] {
    try check(n,jpeg(Detector.decode(input[i]),masked:[box]),config)
}
print("RESULT single \(good)/35, pairs \(pairs)/28, controls \(checks)/37, manual \(manual)/10")
if !failures.isEmpty { print("FAILURES", failures); exit(1) }
