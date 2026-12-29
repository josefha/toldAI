import XCTest

final class ToldUITests: XCTestCase {
    @MainActor func testLabSwitchesDuringPlayback() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--listening-lab"]
        app.launch()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 6))
        app.buttons["Play"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 3))
        app.buttons["Take B"].tap()
        XCTAssertTrue(app.buttons["Take B"].isSelected)
        XCTAssertTrue(app.staticTexts["0:02"].waitForExistence(timeout: 5))
        app.buttons["Pause"].tap()
        XCTAssertTrue(app.buttons["Play"].exists)
    }
    @MainActor func testSignedOutScreenHasRealEmailEntry() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--dark"]
        app.launch()
        guard app.textFields["emailField"].waitForExistence(timeout: 5) else {
            throw XCTSkip("A signed-in account is present. Use a fresh simulator for the signed-out UI check.")
        }
        XCTAssertTrue(app.buttons["authContinue"].exists)
        XCTAssertTrue(app.secureTextFields["passwordField"].exists)
        let method = app.buttons["authMethod"]
        for _ in 0..<6 { if method.isHittable { break }; app.swipeUp() }
        method.tap()
        XCTAssertFalse(app.secureTextFields["passwordField"].exists)
        XCTAssertEqual(app.buttons["authContinue"].label, "Send Code")
        method.tap()
        XCTAssertTrue(app.secureTextFields["passwordField"].exists)
        XCTAssertFalse(app.staticTexts["Demo code: 123456"].exists)
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = "live-sign-in"; attachment.lifetime = .keepAlways; add(attachment)
    }
    @MainActor func testLargeTextSignIn() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--large-type"]
        app.launch()
        guard app.textFields["emailField"].waitForExistence(timeout: 5) else { throw XCTSkip("Use a signed-out simulator.") }
        let button = app.buttons["authContinue"]
        for _ in 0..<6 { if button.isHittable { break }; app.swipeUp() }
        XCTAssertTrue(button.isHittable)
    }
}
