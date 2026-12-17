import XCTest

@MainActor
final class TimerUITests: XCTestCase {
  private let app = XCUIApplication()

  override func setUp() async throws {
    continueAfterFailure = false
    app.launch()
  }

  override func tearDown() async throws {
    app.terminate()
  }

  func testLaunchShowsZero() {
    XCTAssertTrue(app.staticTexts["00:00"].waitForExistence(timeout: 3))
  }

  func testKeyboardEntryStartsCountdown() {
    app.staticTexts["00:00"].doubleClick()
    app.typeText("0130")
    app.typeKey(.return, modifierFlags: [])
    let running = app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH '01:'")).firstMatch
    XCTAssertTrue(running.waitForExistence(timeout: 3))
  }

  func testEscapeCancelsEditing() {
    app.staticTexts["00:00"].doubleClick()
    app.typeText("05")
    app.typeKey(.escape, modifierFlags: [])
    XCTAssertTrue(app.staticTexts["00:00"].waitForExistence(timeout: 2))
  }
}
