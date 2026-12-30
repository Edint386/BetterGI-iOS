import XCTest
@testable import TouchCore

final class GeometryTests: XCTestCase {
    func testLandscapeRetina() throws {
        let s = try TouchSpace(pixels: .init(width: 2796, height: 1290), points: .init(width: 932, height: 430), revision: 1)
        XCTAssertEqual(try s.touch(.init(x: 0.75, y: 0.5)), CGPoint(x: 699, y: 215))
        XCTAssertThrowsError(try s.touch(.init(x: 1, y: 0)))
    }
}
