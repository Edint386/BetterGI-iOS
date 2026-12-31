import XCTest
@testable import TouchCore

final class RecoveryTests: XCTestCase {
    func testMountedDeviceAlwaysUsesDirectPath() {
        for supported in [true, false] {
            for image in [true, false] {
                for record in [true, false] {
                    XCTAssertEqual(RecoveryPlan(frameworksAvailable: true, supportsPairing: supported,
                                                imageReady: image, hasRecord: record), .verifyDirectly)
                }
            }
        }
    }

    func testRestoringRequiresAllThreePrerequisites() {
        for phone in [true, false] {
            for image in [true, false] {
                for record in [true, false] {
                    let next = RecoveryPlan(frameworksAvailable: false, supportsPairing: phone,
                                            imageReady: image, hasRecord: record)
                    let expected: RecoveryPlan = !phone ? .unsupported : !image ? .needImage : !record ? .needPairing : .restore
                    XCTAssertEqual(next, expected)
                }
            }
        }
    }

    func testLocalBonjourIgnoresOtherPhonesAndInvalidPorts() {
        var ports = LocalPairingPorts()
        XCTAssertEqual(ports.preferred, 49152)
        ports.add(49554, local: false)
        for bad in [-1, 0, 443, 49151, 65536] { ports.add(bad, local: true) }
        XCTAssertEqual(ports.discovered, [])
        for port in [49202, 49202, 65535] { ports.add(port, local: true) }
        XCTAssertEqual(ports.discovered, [49202, 65535])
        XCTAssertEqual(ports.preferred, 49202)
    }

    func testImageIsPinnedAndOnlyReferencesRelativeAssets() throws {
        let image = try DeveloperImage.bundled()
        XCTAssertEqual(image.files.count, 5)
        XCTAssertEqual(image.files.first?.path, "BuildManifest.plist")
        XCTAssertEqual(Set(image.components.keys), ["Cryptex1,CryptexInfoPlist", "Cryptex1,GenericDmg",
                                                   "Cryptex1,GenericTrustCache", "Cryptex1,GenericVolume"])
        XCTAssertGreaterThan(image.files.map(\.size).reduce(0,+), 10_000_000)
        XCTAssertFalse(image.files.contains { $0.path.hasPrefix("/") || $0.path.contains("..") })
    }

    func testBridgeFailuresHaveSpecificRecoveryInstructions() {
        for code in Int32(1)...18 {
            XCTAssertFalse(RecoveryIssue(rawValue: code)?.message.isEmpty ?? true)
        }
        XCTAssertTrue(RecoveryIssue.route.message.contains("10.7.0.1/32"))
        XCTAssertTrue(RecoveryIssue.refused.message.contains("Apple"))
        XCTAssertNotEqual(RecoveryIssue.handshake.message, RecoveryIssue.rejected.message)
        XCTAssertTrue(AutomationCheck.failed("developer_framework_unavailable").guidance.contains("手机恢复"))
    }
}
