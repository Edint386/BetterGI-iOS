import XCTest
@testable import TouchCore

final class DeviceSetupTests: XCTestCase {
    private let ready = BackgroundPlan(active: true, audioPlaying: true, locationOptIn: true,
                                        alwaysGranted: true, refreshAvailable: true)

    func testOnlyForegroundVerificationCounts() {
        for result in [AutomationCheck.idle, .frameworksReady, .checkingFrameworks, .opening,
                       .systemPrompt, .failed("session_timeout"), .failed("future_error")] {
            XCTAssertNotEqual(result, .verified)
            XCTAssertFalse(result.guidance.isEmpty)
        }
        XCTAssertTrue(AutomationCheck.opening.inProgress)
        XCTAssertTrue(AutomationCheck.systemPrompt.inProgress)
        XCTAssertFalse(AutomationCheck.verified.inProgress)
        XCTAssertFalse(AutomationCheck.failed("session_unreadable").inProgress)
    }

    func testPermissionAndSessionProblemsHaveDifferentNextSteps() {
        for (code, word) in [("developer_framework_unavailable", "Xcode"), ("session_timeout", "重试"),
                             ("session_unreadable", "读取"), ("foreground_required", "解锁"),
                             ("automation_api_unavailable", "兼容"), ("unknown", "启用 UI 自动化")] {
            let result = AutomationCheck.failed(code)
            XCTAssertTrue(result.guidance.contains(word), code)
            XCTAssertFalse(result.inProgress)
        }
    }

    func testLocationIsNeverAPrerequisiteForAudio() {
        var s = ready
        XCTAssertFalse(s.needLocation)
        s.alwaysGranted = false
        s.locationOptIn = false
        XCTAssertFalse(s.needLocation)
        XCTAssertTrue(s.scheduleRefresh)
    }

    func testLocationRequiresExplicitConsentAndAlwaysForEveryInterruption() {
        for active in [false, true] {
            for audio in [false, true] {
                for allowed in [false, true] {
                    for optedIn in [false, true] {
                        let s = BackgroundPlan(active: active, audioPlaying: audio, locationOptIn: optedIn,
                                               alwaysGranted: allowed, refreshAvailable: true)
                        XCTAssertEqual(s.needLocation, active && !audio && allowed && optedIn)
                    }
                }
            }
        }
    }

    func testRecoveredAudioAndRevocationBothEndLocation() {
        var s = ready
        s.audioPlaying = false
        XCTAssertTrue(s.needLocation)
        s.audioPlaying = true
        XCTAssertFalse(s.needLocation)
        s.audioPlaying = false
        s.alwaysGranted = false
        XCTAssertFalse(s.needLocation)
    }

    func testManualStopDisarmsRecoveryAndRefresh() {
        var s = ready
        s.audioPlaying = false
        s.active = false
        XCTAssertFalse(s.needLocation)
        XCTAssertFalse(s.scheduleRefresh)
        XCTAssertFalse(s.retryAudio(after: 3600, interrupted: false))
    }

    func testUnavailableRefreshCannotCreateAWake() {
        var s = ready
        s.refreshAvailable = false
        XCTAssertFalse(s.scheduleRefresh)
        s.refreshAvailable = true
        XCTAssertTrue(s.scheduleRefresh)
        s.active = false
        XCTAssertFalse(s.scheduleRefresh)
    }

    func testBackgroundWatchdogDoesNotFightAnActiveCall() {
        var s = ready
        XCTAssertFalse(s.retryAudio(after: 600, interrupted: false))
        s.audioPlaying = false
        XCTAssertFalse(s.retryAudio(after: 900, interrupted: true))
        XCTAssertFalse(s.retryAudio(after: 59.9, interrupted: false))
        XCTAssertTrue(s.retryAudio(after: 60, interrupted: false))
    }
}
