import XCTest

@testable import TouchCore

final class ResponseHistoryTests: XCTestCase {
    func testOneFrameUsesContiguousIntervalsAndRoundsOnce() throws {
        var h = ResponseHistory()
        h.record(.investigate, start: 100, received: 100.2037, analyzed: 100.2192, delivered: 100.3211, reused: false)
        let first = try XCTUnwrap(h.entries.first)
        XCTAssertEqual(first.kind, .investigate)
        XCTAssertEqual(first.readMS, 204)
        XCTAssertEqual(first.analysisMS, 15)
        XCTAssertEqual(first.deliveryMS, 102)
        XCTAssertEqual(first.totalMS, 321)
        XCTAssertFalse(first.reused)
    }

    func testPreviewHasNoTouchAndHistoryIsBounded() throws {
        var h = ResponseHistory()
        for i in 0..<14 {
            let now = Double(i)
            h.record(.pickup, start: now, received: now + 0.15, analyzed: now + 0.15, delivered: nil, reused: true)
            h.reusedFrame()
        }
        XCTAssertEqual(h.entries.map(\.id), [14, 13, 12, 11, 10, 9, 8, 7])
        XCTAssertEqual(h.reusedFrames, 14)
        XCTAssertTrue(h.entries.allSatisfy { $0.deliveryMS == nil && $0.totalMS == 150 && $0.reused })
        let fresh = ResponseHistory()
        XCTAssertTrue(fresh.entries.isEmpty)
        XCTAssertEqual(fresh.reusedFrames, 0)
    }

    func testInvalidTimingNeverAppearsAsADelivery() {
        var h = ResponseHistory()
        h.record(.teleport, start: 2, received: 1, analyzed: 3, delivered: 4, reused: false)
        h.record(.teleport, start: 1, received: 2, analyzed: 4, delivered: 3, reused: false)
        h.record(.teleport, start: 1, received: 2, analyzed: 3, delivered: .infinity, reused: true)
        XCTAssertTrue(h.entries.isEmpty)
    }
}
