import CoreGraphics
import XCTest

@testable import TouchCore

/// Count requests for high-resolution pixels directly. These assertions do not depend on
/// how fast the host executes Vision or on the content of a user's image library.
final class FastPathTests: XCTestCase {
    private typealias Tile = (data: [UInt8], width: Int, x: Int, y: Int)
    private let world = CloudWorld.standard
    private let map = CloudMap.standard

    private func frame(_ tiles: [Tile]) throws -> CGImage {
        let w = 569
        let h = 400
        var data = [UInt8](repeating: 35, count: w * h)
        for t in tiles {
            let rows = t.data.count / t.width
            for y in 0..<rows {
                let dest = (t.y + y - rows / 2) * w + t.x - t.width / 2
                data.replaceSubrange(dest..<(dest + t.width), with: t.data[(y * t.width)..<((y + 1) * t.width)])
            }
        }
        let provider = try XCTUnwrap(CGDataProvider(data: Data(data) as CFData))
        return try XCTUnwrap(
            CGImage(
                width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: w,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [], provider: provider, decode: nil,
                shouldInterpolate: false, intent: .defaultIntent))
    }

    private var hud: [Tile] { [(world.menu, 16, 22, 18), (world.hud, 16, 102, 17)] }
    private var ruler: [Tile] { [(map.plus, 12, 18, 164), (map.minus, 12, 18, 236)] }
    private var pageSettings: Settings {
        var s = Settings()
        s.region = .chinaCloud
        s.pickupEnabled = false
        s.dialogueEnabled = false
        s.tools.claimAll = true
        return s
    }

    private func lowResolution(_ frame: CGImage, _ settings: Settings) throws -> Analysis {
        try Detector.analyze(frame, settings: settings, layout: .standard, afterClaim: false, context: ScanContext()) {
            _ in
            throw TouchError.invalidImage
        }
    }

    func testVerifiedInvestigationSkipsExtraOCRAndRespectsItsSwitch() throws {
        let image = try frame(hud + [(world.search, 14, 341, 200), (world.searchText, 24, 364, 200)])
        var s = pageSettings
        s.pickupEnabled = true
        s.basics.investigate = true
        s.tools.extraInteractions = true
        s.tools.interactions = ["调查机关", "采集"]
        let found = try lowResolution(image, s)
        XCTAssertEqual(found.action?.kind, .investigate)
        s.basics.investigate = false
        XCTAssertNil(try lowResolution(image, s).action)
    }

    func testUnconfirmedMagnifierStillReadsText() throws {
        let image = try frame(hud + [(world.search, 14, 341, 200)])
        var s = pageSettings
        s.tools.extraInteractions = true
        XCTAssertThrowsError(try lowResolution(image, s)) { XCTAssertEqual($0 as? TouchError, .invalidImage) }
    }

    func testWorldAndTravelPanelsDoNotTriggerFullPageOCR() throws {
        let s = pageSettings
        let observation = try lowResolution(frame(hud), s)
        XCTAssertTrue(observation.observation.hasWorldAnchor)
        XCTAssertNil(observation.action)
        let footer: [Tile] = [(map.pin, 14, 403, 373), (map.go, 24, 484, 373)]
        let image = try frame(ruler + footer)
        XCTAssertNil(try lowResolution(image, s).action)
        XCTAssertTrue(map.hasTravelControls(try GrayScreen(image)))
        XCTAssertFalse(map.hasTravelControls(try GrayScreen(frame(ruler))))
        XCTAssertFalse(map.hasTravelControls(try GrayScreen(frame(ruler + [footer[0]]))))
        // A zoom ruler alone cannot rule out a valid expedition or reward page.
        XCTAssertThrowsError(try lowResolution(frame(ruler + [(world.hud, 16, 64, 30)]), s))
    }

    func testHangoutFilterAcceptsEveryIconShapeAndSkipsAnAlreadyVerifiedBubble() throws {
        for (name, marks) in Hangout.templates {
            for m in marks {
                let filter = try XCTUnwrap(MarkerSearch.Filter(m))
                let x = name == "skip" ? 54 : (m.width.isMultiple(of: 2) ? 165 : 394)
                let y = name == "skip" ? 30 : 180
                let area =
                    name == "skip"
                    ? CGRect(x: 0, y: 0, width: 0.20, height: 0.13)
                    : Hangout.sides[0].union(Hangout.sides[1])
                let g = try GrayScreen(frame([(m.pixels, m.width, x, y)]))
                XCTAssertTrue(MarkerSearch.possible([filter], in: g, area: area), "\(name) \(m.width)")
                let bubble = CGPoint(x: Double(x) / 569, y: Double(y) / 400)
                XCTAssertFalse(MarkerSearch.possible([filter], in: g, area: area, ignoring: [bubble]))
            }
        }
    }

    func testHangoutRequiresImagesOnlyForRealCandidates() throws {
        let mark = try XCTUnwrap(Hangout.templates["selected"]?.first)
        let g = try GrayScreen(frame([(mark.pixels, mark.width, 175, 195)]))
        let plain = try GrayScreen(frame(hud))
        var s = Settings()
        s.tools.hangout = true
        s.tools.skipHangout = true
        s.tools.routeWords = ["散步"]
        XCTAssertNil(
            try Hangout.options(
                plain, image: { throw TouchError.invalidImage },
                ordinaryBubbles: [], settings: s, layout: .standard))
        XCTAssertThrowsError(
            try Hangout.options(
                g, image: { throw TouchError.invalidImage },
                ordinaryBubbles: [], settings: s, layout: .standard))
        let blank = try frame([])
        let uncertain = try Hangout.options(g, image: { blank }, ordinaryBubbles: [], settings: s, layout: .standard)
        XCTAssertNotNil(uncertain)
        XCTAssertNil(uncertain?.action)
    }

    func testOneRegularBubbleCannotMaskOtherChoices() throws {
        let mark = try XCTUnwrap(Hangout.templates["unselected"]?.last)
        let filter = try XCTUnwrap(MarkerSearch.Filter(mark))
        let g = try GrayScreen(frame([(mark.pixels, mark.width, 142, 160), (mark.pixels, mark.width, 366, 296)]))
        XCTAssertTrue(
            MarkerSearch.possible(
                [filter], in: g, area: Hangout.sides[0].union(Hangout.sides[1]),
                ignoring: [CGPoint(x: 366.0 / 569, y: 296.0 / 400)]))
    }

    func testDimButDistinctSecondMarkerStillRequiresVerification() throws {
        let mark = try XCTUnwrap(Hangout.templates["selected"]?.first)
        let filter = try XCTUnwrap(MarkerSearch.Filter(mark))
        let dim = mark.pixels.map { UInt8(25 + Int($0) / 3) }
        let screen = try GrayScreen(frame([(dim, mark.width, 204, 225)]))
        let existing = CGPoint(x: 366.0 / 569, y: 296.0 / 400)
        XCTAssertTrue(MarkerSearch.possible([filter], in: screen, area: Hangout.sides[0], ignoring: [existing]))
        XCTAssertFalse(MarkerSearch.possible([filter], in: screen, area: Hangout.sides[1]))
    }

    func testOnlyCompleteMapControlsCanSkipRewardDetection() throws {
        let misplaced: [Tile] = [(map.pin, 14, 403, 370), (map.go, 24, 484, 376)]
        XCTAssertFalse(map.hasTravelControls(try GrayScreen(frame(ruler + misplaced))))
        let footer: [Tile] = [(map.pin, 14, 403, 373), (map.go, 24, 484, 373)]
        var s = pageSettings
        s.basics.teleport = true
        let whole = try frame(ruler + footer + [(map.waypoint, 46, 431, 13)])
        let action = try XCTUnwrap(lowResolution(whole, s).action)
        XCTAssertEqual(action.kind, .teleport)
        XCTAssertEqual(action.point.y, 373.0 / 400, accuracy: 0.002)
        s.basics.teleport = false
        XCTAssertNil(try lowResolution(whole, s).action)
    }
}
