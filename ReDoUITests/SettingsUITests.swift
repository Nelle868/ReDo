import XCTest

/// Smoke tests for the Today header and getting out of the test profile.
/// Runs the app on the local test profile with the fake grader, so it
/// never touches Supabase or Gemini.
final class SettingsUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-SkipAuth", "-FakeGrader"]
        app.launch()
    }

    func testGearOpensSettings() {
        let gear = app.buttons["Settings"]
        XCTAssertTrue(gear.waitForExistence(timeout: 10))
        gear.tap()
        XCTAssertTrue(app.buttons["Exit Test Profile"].waitForExistence(timeout: 5),
                      "Tapping the gear should open Settings")
    }

    func testCanExitTestProfile() {
        let gear = app.buttons["Settings"]
        XCTAssertTrue(gear.waitForExistence(timeout: 10))
        gear.tap()
        let exit = app.buttons["Exit Test Profile"]
        XCTAssertTrue(exit.waitForExistence(timeout: 5))
        exit.tap()
        XCTAssertTrue(app.buttons["Use test profile (example problems)"].waitForExistence(timeout: 5),
                      "Exiting should return to the sign-in screen")
    }
}
