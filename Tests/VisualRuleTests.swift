import CoreGraphics
import XCTest

@testable import TouchCore

final class VisualRuleTests: XCTestCase {
    private let width = 569
    private let height = 400
    private func raster(_ patch: [UInt8], columns: Int, x: Int = 366, y: Int = 214) throws -> CGImage {
        let lines = patch.count / columns
        var bytes = [UInt8](repeating: 39, count: width * height)
        for row in 0..<lines {
            let index = (y - lines / 2 + row) * width + x - columns / 2
            bytes.replaceSubrange(index..<index + columns, with: patch[row * columns..<(row + 1) * columns])
        }
        let provider = try XCTUnwrap(CGDataProvider(data: Data(bytes) as CFData))
        return try XCTUnwrap(
            CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
    }

    func testEveryBundledMapCategoryRoundTripsAtProvidedScales() throws {
        var names = Set<String>()
        for icon in CloudMap.symbols {
            let isStatue = icon.name == "StatueOfTheSeven"
            let caption = isStatue ? "七天神像-冰" : icon.name == "TeleportWaypoint" ? "传送锚点" : "地点名称"
            let mark = Label(caption, 0.93, CGRect(x: 0.665, y: 0.52, width: 0.10, height: 0.03))
            let gray = try GrayScreen(raster(icon.pixels, columns: icon.columns))
            if isStatue {
                XCTAssertGreaterThan(
                    gray.bestMatch(icon.pixels, x: 366, y: 214, tolerance: 3, columns: icon.columns).score, 0.89)
            } else {
                XCTAssertEqual(CloudMap.symbol(gray, x: 366, y: 214, text: caption), icon.name, icon.name)
            }
            XCTAssertEqual(CloudMap.topChoice([MapChoice(marker: icon.name, label: mark)], threshold: 0.5), mark)
            names.insert(icon.name)
        }
        XCTAssertEqual(names.count, 26)
        XCTAssertEqual(CloudMap.symbols.count, 52)
    }

    func testHangoutIconsRequireTheCorrectSideOfTheOption() throws {
        for key in ["selected", "unselected"] {
            let icons = try XCTUnwrap(Hangout.templates[key])
            for icon in icons {
                let gray = try GrayScreen(raster(icon.pixels, columns: icon.width))
                let gap = 3 + icon.width / 2
                XCTAssertNotNil(Hangout.icon(gray, edge: 366 - gap, y: 214, onLeft: true), key)
                XCTAssertNotNil(Hangout.icon(gray, edge: 366 + gap, y: 214, onLeft: false), key)
                XCTAssertNil(Hangout.icon(gray, edge: 366 + icon.width / 2, y: 214, onLeft: true))
                XCTAssertNotNil(Hangout.icon(gray, edge: 366 + icon.width / 2, y: 214, onLeft: true, allowInset:true))
                XCTAssertNotNil(Hangout.icon(gray, edge: 366 - icon.width / 2, y: 214, onLeft: false, allowInset:true))
                XCTAssertNil(Hangout.icon(gray, edge: 220, y: 214, onLeft: true))
            }
        }
        let skip = try XCTUnwrap(Hangout.templates["skip"]?.first)
        let screen = try GrayScreen(raster(skip.pixels, columns: skip.width))
        XCTAssertNotNil(Hangout.icon(screen, edge: 366 + skip.width / 2 + 3, y: 214, onLeft: false, keys: ["skip"]))
    }

    func testAmbiguousWaypointsAreNotResolvedByTemplateOrder() {
        let mixed: [String: Float] = ["PortableWaypoint": 0.94, "SubSpaceWaypoint": 0.95]
        XCTAssertNil(CloudMap.resolve(mixed, text: "未知地点"))
        XCTAssertEqual(CloudMap.resolve(mixed, text: "洞天锚点"), "SubSpaceWaypoint")
        XCTAssertEqual(CloudMap.resolve(mixed, text: "口袋锚点"), "PortableWaypoint")
        XCTAssertNil(CloudMap.resolve(["PortableWaypoint": 0.90, "SubSpaceWaypoint": 0.99], text: "口袋锚点"))
        XCTAssertNil(CloudMap.resolve(["SubSpaceWaypoint": 0.99], text: "口袋锚点"))
        XCTAssertNil(CloudMap.resolve(["Domain": 0.99, "SubSpaceWaypoint": 0.94], text: "洞天锚点"))
    }

    func testLeftSideChoiceNeedsHangoutProof() {
        var s = Settings()
        s.choiceEnabled = true
        s.tools.hangout = true
        s.tools.routeWords = ["回酒会"]
        var o = Observation()
        o.hasDialogueAnchor = true
        o.options = [
            Label("我觉得可以先回酒会", 0.91, CGRect(x: 0.12, y: 0.33, width: 0.24, height: 0.03)),
            Label("先不回去", 0.96, CGRect(x: 0.69, y: 0.43, width: 0.15, height: 0.03)),
        ]
        o.markedOptions = o.options
        XCTAssertNil(Detector.decide(o, settings: s).action)
        o.hangoutChoices = true
        XCTAssertEqual(Detector.decide(o, settings: s).action?.point.x, 0.24)
        s.tools.hangout = false
        XCTAssertNil(Detector.decide(o, settings: s).action)
    }

    func testManualFoodPatchIsBoundToTheFoodAndLayout() throws {
        let icon = DailyUI.standard.pass
        let picture = try raster(icon, columns: 20, x: 180, y: 160)
        let point = CGPoint(x: 180.0 / 569, y: 0.4)
        let mark = try ControlMark(role: .foodIcon, center: point, image: picture, item: "甜甜花酿鸡")
        let gray = try GrayScreen(picture)
        XCTAssertNotNil(mark.match(gray, item: "甜甜花酿鸡"))
        XCTAssertNil(mark.match(gray, item: "薄荷"))
        XCTAssertNil(
            mark.match(try GrayScreen(raster(DailyUI.standard.bag, columns: 20, x: 180, y: 160)), item: "甜甜花酿鸡"))
        XCTAssertThrowsError(try ControlMark(role: .book, center: point, image: picture))
        var s = Settings()
        s.tools.save(mark)
        s.tools.save(mark)
        XCTAssertEqual(s.tools.learned.count, 1)
        s.clearAnchors()
        XCTAssertTrue(s.tools.learned.isEmpty)
    }
}
