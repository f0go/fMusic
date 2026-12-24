import XCTest
import UIKit

@MainActor
final class UniversalLayoutTests: XCTestCase {
    func testUniversalNavigationAndRotation() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(es)", "-AppleLocale", "es_ES"]
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = .portrait }
        app.launch()
        let localFiles = app.buttons["onboarding.localFiles"]
        if localFiles.waitForExistence(timeout: 10) {
            capture("Welcome-portrait")
            if UIDevice.current.userInterfaceIdiom == .pad {
                XCUIDevice.shared.orientation = .landscapeLeft
                XCTAssertTrue(localFiles.isHittable)
                capture("Welcome-landscape")
            }
            localFiles.tap()
            let openLibrary = app.buttons["onboarding.openLocalLibrary"]
            XCTAssertTrue(openLibrary.waitForExistence(timeout: 5))
            openLibrary.tap()
        }
        XCTAssertTrue(app.buttons["Biblioteca"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["Biblioteca"].firstMatch.tap()
        capture("Library-navigation")
        if UIDevice.current.userInterfaceIdiom == .pad {
            XCUIDevice.shared.orientation = .portrait
            XCTAssertTrue(app.buttons["Biblioteca"].firstMatch.waitForExistence(timeout: 5))
            capture("Library-portrait")
        }
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
