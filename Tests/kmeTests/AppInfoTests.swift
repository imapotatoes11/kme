import XCTest
@testable import kme

final class AppInfoTests: XCTestCase {
    func testV2ReleaseIdentity() {
        XCTAssertEqual(AppInfo.version, "2.0")
        XCTAssertTrue(AppInfo.helpText.hasPrefix("kme 2.0 —"))
    }

    func testHelpDocumentsBareVault() {
        XCTAssertTrue(AppInfo.helpText.contains("--vault         Open the configured vault"),
                      "the bare --vault form must be discoverable in the help")
    }
}
