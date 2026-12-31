#if targetEnvironment(simulator)
import AVFoundation
import CoreLocation
import UIKit
import TouchCore

/// 仅本地模拟器。通过与正式包相同的只读验证路径打开并关闭会话，全程不调用 touch。
@MainActor
enum ReadinessProbe {
    static func run() async {
        let withLocation = ProcessInfo.processInfo.environment["TOUCH_SETUP_LOCATION_QA"] == "1"
        let log = URL.documentsDirectory.appendingPathComponent("readiness.log")
        func record(_ message: String) {
            let prior = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
            try? (prior + message + "\n").write(to: log, atomically: true, encoding: .utf8)
        }
        for _ in 0..<180 where UIApplication.shared.applicationState != .active {
            try? await Task.sleep(for: .milliseconds(100))
        }
        let result = await PhoneSession.probe(automation: false)
        record("frameworks \(result)")
        guard result == .frameworksReady else { record("FAIL frameworks"); return }
        for i in 1...2 {
            let verified = await PhoneSession.probe(automation: true)
            record("session \(i) \(verified)")
            guard verified == .verified else { record("FAIL verification"); return }
        }
        let service = SessionBackground()
        service.select(.mixedAudio)
        service.optIntoLocation(withLocation)
        if withLocation && service.authorization != .authorizedAlways {
            record("FAIL location test requires a dedicated simulator grant"); return
        }
        defer { service.stop() }
        service.testAudio()
        try? await Task.sleep(for: .seconds(1.5))
        guard service.testPassed == true && !service.active && !service.testing && !service.locationRunning else {
            record("FAIL audio test"); return
        }
        record("one-second audio test stopped")
        guard service.start(), service.active && service.audioPlaying else { record("FAIL activation"); return }
        let session = AVAudioSession.sharedInstance()
        guard session.category == .playback && session.categoryOptions.contains(.mixWithOthers) else {
            record("FAIL audio policy"); return
        }
        func interrupt(_ type: AVAudioSession.InterruptionType) {
            NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: session,
                                             userInfo: [AVAudioSessionInterruptionTypeKey: type.rawValue])
        }
        interrupt(.began)
        try? await Task.sleep(for: .milliseconds(600))
        guard !service.audioPlaying && service.locationRunning == withLocation else { record("FAIL interruption"); return }
        record(withLocation ? "simulated interruption: location fallback active" : "simulated interruption paused; no location request")
        interrupt(.ended)
        try? await Task.sleep(for: .seconds(1.5))
        guard service.audioPlaying && !service.locationRunning else { record("FAIL audio restart"); return }
        record("audio recovered; location stopped")
        record("audio-live")
        let start = ProcessInfo.processInfo.systemUptime
        var ticks = 0
        while ProcessInfo.processInfo.systemUptime - start < 70 {
            try? await Task.sleep(for: .seconds(2))
            if UIApplication.shared.applicationState == .background && service.audioPlaying {
                ticks += 1
                if ticks == 1 || ticks % 5 == 0 {
                    record("background audio \(Int(ProcessInfo.processInfo.systemUptime - start))s")
                }
            }
        }
        guard ticks >= 20, service.active, service.audioPlaying, !service.locationRunning else {
            record("FAIL background ticks \(ticks)"); return
        }
        interrupt(.began)
        interrupt(.ended)
        service.stop()
        try? await Task.sleep(for: .seconds(1))
        guard !service.active && !service.audioPlaying && !service.locationRunning && !service.refreshScheduled else {
            record("FAIL retained resources"); return
        }
        record("PASS stopped, no resource held; background ticks \(ticks)")
    }
}
#endif
