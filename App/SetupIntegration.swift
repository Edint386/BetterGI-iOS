#if BGI_SETUP_QA && DEBUG && targetEnvironment(simulator)
import ActivityKit
import SwiftUI
import TouchCore

/// 只用于专用模拟器的独立构建。XCUITest 不能同时持有系统自动化会话。
@MainActor
enum SetupIntegration {
    private static func log(_ message: String) {
        let file = URL.documentsDirectory.appendingPathComponent("setup-integration.log")
        let text = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        try? (text + message + "\n").write(to: file, atomically: true, encoding: .utf8)
    }

    private static func wait(_ seconds: Int, for ready: () -> Bool) async -> Bool {
        for _ in 0..<(seconds * 5) {
            if ready() { return true }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return ready()
    }

    static func run(_ controller: RunController) async {
        guard ProcessInfo.processInfo.environment["BGI_SETUP_ONLY"] == "1" else { return }
        if ProcessInfo.processInfo.environment["BGI_RECOVERY_QA"] == "1" {
            do { try await checkRecovery() }
            catch { log("FAIL recovery QA \(error)"); return }
        }
        guard await wait(45, for: { controller.access == .frameworksReady }) else {
            log("FAIL framework readiness \(controller.access)"); return
        }
        log("frameworks ready")
        controller.checkDevice(automation: true)
        guard await wait(90, for: { !controller.access.inProgress }) && controller.access == .verified else {
            log("FAIL UI automation \(controller.access)"); return
        }
        log("verified and closed read-only probe")
        if UserDefaults.standard.string(forKey: SessionBackground.modeKey) == nil {
            guard controller.keeper.mode == .mixedAudio else { log("FAIL default background mode"); return }
            log("unconfigured phone selected continuous mode")
        } else {
            controller.keeper.select(.mixedAudio)
        }
        controller.keeper.optIntoLocation(false)
        controller.dismissSetup()
        try? await Task.sleep(for: .seconds(1))
        controller.start(armed: false)
        defer { if controller.state.running { controller.stop() } }
        guard await wait(150, for: { !controller.state.running || controller.state.paused }) else {
            log("FAIL no session result"); return
        }
        guard controller.state.running, !controller.armed, controller.keeper.audioPlaying,
              controller.state.access == .verified, controller.state.sent == 0 else {
            log("FAIL observation \(controller.state.status)"); return
        }
        log("observation active; audio running; no touches")
        let expectedStop: SessionEnd
        if let item = Activity<SessionActivity>.activities.first {
            expectedStop = .activityStop
            log("activity present")
            do {
                _ = try await StopMonitoring(sessionID: UUID().uuidString).perform()
                guard controller.state.running else { log("FAIL stale stop accepted"); return }
                _ = try await StopMonitoring(sessionID: item.attributes.sessionID).perform()
            } catch {
                log("FAIL stop intent")
                return
            }
        } else {
            expectedStop = .manual
            log("activity unavailable; stopping from app")
            controller.stop()
        }
        guard await wait(8, for: { Activity<SessionActivity>.activities.isEmpty }),
              !controller.state.running, !controller.keeper.active, !controller.keeper.locationRunning,
              !controller.keeper.audioPlaying, !controller.keeper.refreshScheduled,
              controller.lastEnd == expectedStop, controller.lastEnd?.completed == true else {
            log("FAIL retained background resources"); return
        }
        log("successful stop \(expectedStop.rawValue)")
        log("PASS stopped and released")
    }

    /// Dedicated simulator only. No Wi-Fi, Apple, Bonjour publication, or actual pairing.
    private static func checkRecovery() async throws {
        guard try !LocalPairingRecord.exists() else { throw RecoveryIssue.keychain }
        let initial = Data(repeating: 0x11, count: 64)
        let replacement = Data(repeating: 0x22, count: 64)
        guard LocalPairingRecord.save(initial) else { throw RecoveryIssue.keychain }
        defer { try? LocalPairingRecord.forget() }
        guard try LocalPairingRecord.exists(), try LocalPairingRecord.read() == initial,
              LocalPairingRecord.save(replacement), try LocalPairingRecord.read() == replacement
        else { throw RecoveryIssue.keychain }
        let worker = RecoveryWorker { _ in log("FAIL unexpected bridge event") }
        do {
            try await worker.execute(.test, port: 49152)
            throw RecoveryIssue.internalError
        } catch RecoveryIssue.record {}
        worker.cancel()
        do {
            try await worker.execute(.pair, port: 0)
            throw RecoveryIssue.internalError
        } catch RecoveryIssue.cancelled {}
        try LocalPairingRecord.forget()
        guard try !LocalPairingRecord.exists() else { throw RecoveryIssue.keychain }
        log("keychain save, replace, remove; malformed record rejected; cancelled before pairing")
        try await Task.detached {
            let image = try DeveloperImage.bundled()
            let files = FileManager.default
            let sample = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            defer { try? files.removeItem(at: sample) }
            let folder = RecoveryStorage.directory(image)
            guard try RecoveryStorage.inspect() == image.build,
                  try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true
            else { throw RecoveryIssue.image }
            try files.copyItem(at: folder, to: sample)
            guard try RecoveryStorage.importFolder(sample) == image.build else { throw RecoveryIssue.importFailed }
            let item = image.files.min(by: { $0.size < $1.size })!
            let file = sample.appendingPathComponent(item.path)
            try Data(repeating: 0, count: item.size).write(to: file)
            do {
                _ = try RecoveryStorage.importFolder(sample)
                throw RecoveryIssue.internalError
            } catch RecoveryIssue.image {}
            try files.removeItem(at: file)
            try files.createSymbolicLink(at: file, withDestinationURL: folder.appendingPathComponent(item.path))
            do {
                _ = try RecoveryStorage.importFolder(sample)
                throw RecoveryIssue.internalError
            } catch RecoveryIssue.image {}
            guard try RecoveryStorage.inspect() == image.build else { throw RecoveryIssue.image }
        }.value
        log("verified five files; replaced image; rejected corrupt and symlink input; cache intact")
    }
}
#endif
