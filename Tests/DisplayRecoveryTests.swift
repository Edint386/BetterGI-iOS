import XCTest
@testable import TouchCore

final class DisplayRecoveryTests: XCTestCase {
    func stamp(_ t: Double, revision: UInt64 = 1, generation: UInt64 = 1) throws -> FrameStamp {
        let space = try TouchSpace(pixels: .init(width: 1138, height: 801), points: .init(width: 951, height: 669), revision: revision)
        return FrameStamp(target: Region.china.rawValue, space: space, generation: generation, capturedAt: t)
    }

    func testTransientFailureNeedsTwoNewFrames() throws {
        for code in ["display_changed_during_screenshot", "capture_panel_unconfirmed", "capture_panel_changed",
                     "capture_geometry_changed", "capture_viewport_changed", "capture_request_changed",
                     "target_display_unavailable", "target_pane_unconfirmed", "screenshot_does_not_match_active_display"] {
            var recovery = DisplayRecovery()
            XCTAssertEqual(recovery.accept(try stamp(0), orientation: 3, now: 0), .ready)
            if case .waiting = recovery.interrupt(code, now: 0.1) {} else { XCTFail(code) }
            XCTAssertNotEqual(recovery.accept(try stamp(0.3), orientation: 3, now: 0.31), .ready)
            XCTAssertNotEqual(recovery.accept(try stamp(0.3), orientation: 3, now: 0.32), .ready)
            XCTAssertEqual(recovery.accept(try stamp(0.6), orientation: 3, now: 0.7), .ready)
            XCTAssertFalse(recovery.isWaiting)
            XCTAssertEqual(recovery.interruptions, 1)
        }
    }

    func testChangeWithoutErrorAndSecondFailureInvalidateConfirmation() throws {
        var r = DisplayRecovery()
        XCTAssertEqual(r.accept(try stamp(0), orientation: 3, now: 0), .ready)
        XCTAssertNotEqual(r.accept(try stamp(0.3), orientation: 4, now: 0.4), .ready)
        XCTAssertNotEqual(r.accept(try stamp(0.6, revision: 2), orientation: 4, now: 0.7), .ready)
        _ = r.interrupt("capture_panel_unconfirmed", now: 0.8)
        XCTAssertNotEqual(r.accept(try stamp(1, revision: 2), orientation: 4, now: 1.1), .ready)
        XCTAssertEqual(r.accept(try stamp(1.4, revision: 2), orientation: 4, now: 1.6), .ready)
    }

    func testOldFramesCannotResumeAndDeadlineDoesNotSlide() throws {
        var r = DisplayRecovery(timeout: 8)
        _ = r.interrupt("capture_panel_changed", now: 0)
        XCTAssertNotEqual(r.accept(try stamp(0.1), orientation: 3, now: 3), .ready)
        XCTAssertNotEqual(r.accept(try stamp(3.1), orientation: 3, now: 3.2), .ready)
        _ = r.interrupt("target_display_unavailable", now: 7)
        if case .stop = r.accept(try stamp(8), orientation: 3, now: 8.01) {} else { XCTFail() }
        XCTAssertEqual(r.interruptions, 1)
    }

    func testUnknownErrorsAndSessionReplacementStop() throws {
        var r = DisplayRecovery()
        if case .stop = r.interrupt("not_authorized", now: 1) {} else { XCTFail() }
        _ = r.accept(try stamp(2), orientation: 3, now: 2.1)
        if case .stop = r.accept(try stamp(3, generation: 2), orientation: 3, now: 3.1) {} else { XCTFail() }
    }

    func testChangedReasonUpdatesMessageWithoutRestartingTimer() {
        var recovery = DisplayRecovery(timeout: 8)
        _ = recovery.interrupt("target_interrupted", now: 1)
        let next = recovery.interrupt("capture_panel_changed", now: 7)
        guard case .waiting(let message) = next else { return XCTFail() }
        XCTAssertTrue(message.contains("Duo"))
        XCTAssertFalse(message.contains("前台"))
        XCTAssertEqual(recovery.interruptions, 1)
        guard case .stop(let reason) = recovery.expired(at: 9) else { return XCTFail() }
        XCTAssertTrue(reason.contains("Duo"))
    }
}
