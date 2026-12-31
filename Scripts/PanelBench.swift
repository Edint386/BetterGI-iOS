import CoreGraphics
import Foundation
import TouchCore

@main
enum PanelBench {
    /// Exercise both half-screen crops including real Vision output, relative marker
    /// alignment, the selected ending, conflicting routes and the no-icon negative.
    static func verifyHangout() throws -> Bool {
        struct Tile: Decodable { let width: Int; let pixels: [UInt8] }
        let url = URL(fileURLWithPath:"Core/Resources/HangoutMarkers.json")
        let templates = try JSONDecoder().decode([String:[Tile]].self,from:Data(contentsOf:url))
        let scene = DailyScreens.image(30)
        let ctx = CGContext(data:nil,width:1440,height:990,bitsPerComponent:8,bytesPerRow:0,
            space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.draw(scene,in:CGRect(x:0,y:0,width:1440,height:990))
        ctx.interpolationQuality = .none
        for (key,x,y) in [("selected",0.278*1440+178,0.45),("unselected",0.736*1440-159,0.56)] {
            guard let tile = templates[key]?.first(where:{$0.width==16}),
                let source = CGDataProvider(data:Data(tile.pixels) as CFData) else { return false }
            let height = tile.pixels.count/tile.width
            let w = Double(tile.width)*990/400
            let h = Double(height)*990/400
            guard let icon = CGImage(width:tile.width,height:height,bitsPerComponent:8,bitsPerPixel:8,
                bytesPerRow:tile.width,space:CGColorSpaceCreateDeviceGray(),bitmapInfo:[],provider:source,
                decode:nil,shouldInterpolate:false,intent:.defaultIntent) else { return false }
            ctx.draw(icon,in:CGRect(x:x-w/2,y:(1-y)*990-h/2,width:w,height:h))
        }
        let marked = ctx.makeImage()!
        var s = Settings()
        s.region = .chinaCloud
        s.pickupEnabled = false
        s.dialogueEnabled = true
        s.choiceEnabled = false
        s.tools.hangout = true
        s.tools.actor = "琳妮特"
        guard let key = DailyOptions.optionRoutes[s.tools.actor]?.first(where:{$0.value.contains("两边都放着不管")})?.key else {return false}
        s.tools.ending = key
        guard try Detector.analyze(scene,settings:s).action == nil else { return false }
        let left = try Detector.analyze(marked,settings:s)
        s.tools.routeWords = ["试试别的办法"]
        let both = try Detector.analyze(marked,settings:s)
        s.tools.ending = ""
        let right = try Detector.analyze(marked,settings:s)
        print("route",left.reason,both.reason,right.reason,"lines",left.observation.markedOptions.count)
        return left.action?.kind == .choose && (left.action?.point.x ?? 1)<0.45 && both.action == nil &&
            right.action?.kind == .choose && (right.action?.point.x ?? 0)>0.55
    }

    static func verifyMailAndPass(_ world:CGImage) throws -> Bool {
        let size = CGSize(width:1440,height:990)
        let ctx = CGContext(data:nil,width:1440,height:990,bitsPerComponent:8,bytesPerRow:0,
            space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.draw(world,in:CGRect(origin:.zero,size:size))
        ctx.setFillColor(gray:0.1,alpha:1)
        ctx.fill(CGRect(x:0.565,y:0.405,width:0.23,height:0.20).scaled(to:size))
        let hud = ctx.makeImage()!
        var s = Settings()
        s.region = .chinaCloud
        s.pickupEnabled = false
        s.dialogueEnabled = false
        s.basics.mail = true
        s.basics.battlePass = true
        s.tools.openMail = true
        s.tools.openPass = true
        let space = try TouchSpace(pixels:size,points:size,revision:1)
        var policy = SessionPolicy(settings:s,armed:true)
        let sequence: [(CGImage, ActionKind)] = [(hud,.openMenu),(DailyScreens.image(23),.openMail),
            (DailyScreens.image(19),.mail),(hud,.openPass),(DailyScreens.image(20),.battlePass)]
        for (step,(image,kind)) in sequence.enumerated() {
            var sent: ActionKind?
            for delta in [0.0,0.24] {
                let time = Double(step)*1.5 + delta
                let result = try Detector.analyze(image,settings:s,afterClaim:policy.awaitingReward(at:time),context:policy.context(at:time))
                let stamp = FrameStamp(target:s.region.rawValue,space:space,generation:1,capturedAt:time)
                if case .tap(let action) = policy.consider(result,stamp:stamp,now:time+0.01) {
                    sent = action.kind
                    policy.delivered(action,at:time+0.03)
                }
                if delta>0 && sent != kind {
                    print("entry mismatch",kind.rawValue,result.reason,result.observation.pageLabels.map(\.text))
                    return false
                }
            }
        }
        return try Detector.analyze(hud,settings:s,context:policy.context(at:10)).action == nil
    }

    /// Embed test-only numerals in the bottom strip of the provided real HUD.
    /// Never store the composed frame. Leave the top HUD and action buttons intact.
    static func verifyTimers(_ source: CGImage) throws -> Bool {
        var s = Settings()
        s.region = .chinaCloud
        s.dialogueEnabled = false
        s.pickupEnabled = false
        s.tools.cooldowns = true
        let policy = SessionPolicy(settings: s, armed: false)
        var clock = SkillClock()
        let size = CGSize(width: 1440, height: 990)
        for i in 0...1 {
            let ctx = CGContext(
                data: nil, width: 1440, height: 990, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            ctx.draw(source, in: CGRect(origin: .zero, size: size))
            ctx.clip(to: CGRect(x: 0.59, y: 0.022, width: 0.18, height: 0.148).scaled(to: size))
            ctx.draw(DailyScreens.image(24 + i), in: CGRect(origin: .zero, size: size))
            let time = Double(i)
            let result = try Detector.analyze(ctx.makeImage()!, settings: s, context: policy.context(at: time))
            guard result.action == nil, result.observation.hasWorldAnchor,
                let reading = result.observation.skillReading
            else { return false }
            print("HUD", i, reading)
            clock.read(reading, at: time)
            if i == 0 && (clock.skillEnd != nil || clock.burstEnd != nil) { return false }
        }
        guard let e = clock.skillEnd, let q = clock.burstEnd else { return false }
        return abs(e - 8.2) < 0.01 && abs(q - 12.0) < 0.01
    }

    static func verifyRecovery(_ source: CGImage) throws -> Bool {
        let size = CGSize(width: 1440, height: 990)
        func sample(_ index: Int) -> CGImage {
            let ctx = CGContext(
                data: nil, width: 1440, height: 990, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            ctx.draw(source, in: CGRect(origin: .zero, size: size))
            ctx.setFillColor(gray: 0.1, alpha: 1)
            ctx.fill(CGRect(x: 0.565, y: 0.405, width: 0.23, height: 0.20).scaled(to: size))
            ctx.clip(to: CGRect(x: 0.275, y: 0.025, width: 0.35, height: 0.10).scaled(to: size))
            ctx.draw(DailyScreens.image(index), in: CGRect(origin: .zero, size: size))
            return ctx.makeImage()!
        }
        var s = Settings()
        s.region = .chinaCloud
        s.pickupEnabled = false
        s.dialogueEnabled = false
        s.tools.lowHealth = true
        let low = sample(26)
        let point = CGPoint(x: 0.322, y: 0.922)
        guard try Detector.analyze(low, settings: s).action == nil else { return false }
        s.tools.save(try ControlMark(role: .recovery, center: point, image: low))
        let space = try TouchSpace(pixels: size, points: size, revision: 1)
        var policy = SessionPolicy(settings: s, armed: true)
        var taps = 0
        for t in [0.0, 0.22, 0.51, 1.20] {
            let result = try Detector.analyze(low, settings: s, context: policy.context(at: t))
            let stamp = FrameStamp(target: s.region.rawValue, space: space, generation: 1, capturedAt: t)
            if case .tap(let action) = policy.consider(result, stamp: stamp, now: t + 0.02) {
                guard t == 0.22, action.kind == .recovery, abs(point.x - action.point.x) < 0.01,
                    abs(point.y - action.point.y) < 0.01
                else { return false }
                taps += 1
                policy.delivered(action, at: t + 0.05)
            }
        }
        for i in 27...29 {
            let negative = try Detector.analyze(sample(i), settings: s)
            if negative.action != nil {
                print("Unexpected action", i)
                return false
            }
        }
        return taps == 1
    }

    static func main() throws {
        guard CommandLine.arguments.count == 3 else {
            print("用法 panel-bench 凯瑟琳菜单 IMG_9453.PNG")
            exit(2)
        }
        let size = CGSize(width: 1440, height: 990)
        let s = DailyScreens.settings()
        let space = try TouchSpace(pixels: size, points: size, revision: 1)
        var policy = SessionPolicy(settings: s, armed: true)
        var now = 0.0
        var failures = [Int]()
        let shot = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
        let menu = try Detector.decode(shot)
        for i in DailyScreens.targets.indices {
            try autoreleasepool {
                let scene = i == 0 ? menu : DailyScreens.image(i)
                let result = try Detector.analyze(
                    scene, settings: s, afterClaim: policy.awaitingReward(at: now), context: policy.context(at: now))
                let expected = DailyScreens.targets[i].0
                var sent: Suggestion?
                for delta in [0.0, 0.3] {
                    let stamp = FrameStamp(
                        target: s.region.rawValue, space: space, generation: 1, capturedAt: now + delta)
                    if case .tap(let a) = policy.consider(result, stamp: stamp, now: now + delta + 0.02) {
                        sent = a
                        policy.delivered(a, at: now + delta + 0.04)
                    }
                }
                let ok = sent?.kind == expected && DailyScreens.accepts(sent?.point ?? .zero, index: i)
                if !ok { failures.append(i) }
                print(ok ? "PASS" : "FAIL", i, expected.rawValue, sent?.kind.rawValue ?? "-", result.reason)
                fflush(stdout)
                now += 1.25
            }
        }
        for i in [13, 14, 15, 16, 21, 22] {
            let image = DailyScreens.image(i)
            let result = try Detector.analyze(image, settings: s, context: policy.context(at: now))
            if result.action != nil { failures.append(i) }
            print(result.action == nil ? "PASS" : "FAIL", i, "negative", result.reason)
        }
        var stove = SessionPolicy(settings: s, armed: true)
        var cooking = [ActionKind]()
        for (n, i) in [17, 17, 18, 18].enumerated() {
            let t = Double(n) * 0.2
            let result = try Detector.analyze(DailyScreens.image(i), settings: s, context: stove.context(at: t))
            let stamp = FrameStamp(target: s.region.rawValue, space: space, generation: 4, capturedAt: t)
            if case .tap(let a) = stove.consider(result, stamp: stamp, now: t + 0.02) {
                stove.delivered(a, at: t + 0.04)
                cooking.append(a.kind)
                if n != 2 { failures.append(170 + n) }
            }
        }
        if cooking != [.cook] { failures.append(17) }
        print(cooking == [.cook] ? "PASS" : "FAIL", "gauge", cooking)
        let world = try Detector.decode(Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2])))
        let ok = try verifyTimers(world)
        if !ok { failures.append(24) }
        print(ok ? "PASS" : "FAIL", "skill timers")
        let heal = try verifyRecovery(world)
        if !heal { failures.append(26) }
        print(heal ? "PASS" : "FAIL", "recovery HP, button, cooldown and negative cases")
        let route = try verifyHangout()
        if !route { failures.append(30) }
        print(route ? "PASS" : "FAIL", "hangout markers, left/right, conflict and absent icons")
        let entry = try verifyMailAndPass(world)
        if !entry { failures.append(31) }
        print(entry ? "PASS" : "FAIL", "HUD, menu, mail, claim, HUD, pass, claim, no repeated entry")
        print("Failures", failures)
        if !failures.isEmpty { exit(1) }
    }
}
