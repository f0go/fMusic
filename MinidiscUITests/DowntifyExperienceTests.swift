import XCTest

@MainActor
final class DowntifyExperienceTests: XCTestCase {
    func testSearchConnectionSongAndPlaylistQueue() throws {
        guard ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] == "Minidisc UX Verification" else {
            throw XCTSkip("Uses the dedicated verification simulator and local Downtify fixture.")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(es)", "-AppleLocale", "es_ES"]
        app.launch()
        if app.buttons["onboarding.localFiles"].waitForExistence(timeout: 5) {
            app.buttons["onboarding.localFiles"].tap()
            app.buttons["onboarding.openLocalLibrary"].tap()
        }
        let searchTab = app.tabBars.buttons["Buscar"]
        XCTAssertTrue(searchTab.waitForExistence(timeout: 10))
        searchTab.tap()
        app.segmentedControls.buttons["Downtify"].tap()
        XCTAssertTrue(app.buttons["Configurar"].firstMatch.waitForExistence(timeout: 5))
        print("DOWNTIFY_CAPTURE_SETUP")
        sleep(3)
        app.buttons["Configurar"].firstMatch.tap()
        if app.buttons["Desconectar"].exists { app.buttons["Desconectar"].tap() }
        let url = app.textFields["URL del servidor"]
        XCTAssertTrue(url.waitForExistence(timeout: 5))
        url.tap()
        if let existing = url.value as? String, existing.hasPrefix("http") {
            url.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: existing.count))
        }
        for character in "http://127.0.0.1:18993" { url.typeText(String(character)) }
        app.textFields["Nombre de usuario"].tap()
        app.textFields["Nombre de usuario"].typeText("fixture")
        app.secureTextFields.firstMatch.tap()
        app.secureTextFields.firstMatch.typeText("fixture")
        app.buttons["Conectar"].tap()
        let proxySignIn = app.buttons["Iniciar sesión en Umbrel"]
        if proxySignIn.waitForExistence(timeout: 5) {
            print("DOWNTIFY_CAPTURE_PROXY")
            sleep(3)
            proxySignIn.tap()
            let approve = app.webViews.buttons["Approve fixture session"]
            XCTAssertTrue(approve.waitForExistence(timeout: 10))
            print("DOWNTIFY_CAPTURE_BROWSER")
            sleep(3)
            approve.tap()
            XCTAssertTrue(app.webViews.staticTexts["Signed in"].waitForExistence(timeout: 5))
            app.navigationBars["Umbrel"].buttons["Hecho"].tap()
            app.buttons["Conectar"].tap()
        }
        XCTAssertTrue(app.staticTexts["Conectado"].waitForExistence(timeout: 10))
        print("DOWNTIFY_CAPTURE_SETTINGS")
        sleep(3)
        app.buttons["Hecho"].tap()
        let search = app.searchFields.firstMatch
        search.tap()
        for character in "Midnight" { search.typeText(String(character)) }
        search.typeText("\n")
        XCTAssertTrue(app.staticTexts["Midnight City"].waitForExistence(timeout: 10))
        app.buttons["Descargar en Downtify"].tap()
        XCTAssertTrue(app.buttons["En la cola de Downtify"].waitForExistence(timeout: 10))
        print("DOWNTIFY_CAPTURE_SONG")
        sleep(3)
        search.tap()
        search.buttons.firstMatch.tap()
        for character in "https://open.spotify.com/playlist/fixture" { search.typeText(String(character)) }
        search.typeText("\n")
        XCTAssertTrue(app.staticTexts["Night Drive"].waitForExistence(timeout: 10))
        app.buttons["Descargar en Downtify"].tap()
        XCTAssertTrue(app.buttons["En la cola de Downtify"].waitForExistence(timeout: 10))
        print("DOWNTIFY_CAPTURE_PLAYLIST")
        sleep(3)
        app.segmentedControls.buttons["Local"].tap()
        XCTAssertFalse(app.staticTexts["Night Drive"].exists)
    }
}
