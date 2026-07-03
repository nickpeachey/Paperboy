//
//  PaperboyUITests.swift
//  PaperboyUITests
//
//  UI automation for the Delivery Rush menu flow.
//

import XCTest

final class PaperboyUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Launches the app, verifies the main menu, and navigates into route selection.
    @MainActor
    func testMainMenuToRouteSelect() throws {
        let app = XCUIApplication()
        app.launch()

        // Main menu is visible.
        XCTAssertTrue(app.staticTexts["Delivery Rush"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Play"].exists)
        XCTAssertTrue(app.buttons["Garage"].exists)
        XCTAssertTrue(app.buttons["Settings"].exists)

        // Navigate to route selection; starter neighborhood should be listed.
        app.buttons["Play"].tap()
        XCTAssertTrue(app.navigationBars["Select Route"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Sunnyside Suburb"].waitForExistence(timeout: 5))
    }

    /// Garage lists the starter bike and upgrade rows.
    @MainActor
    func testGarageShowsBikesAndUpgrades() throws {
        let app = XCUIApplication()
        app.launch()

        app.buttons["Garage"].tap()
        XCTAssertTrue(app.navigationBars["Garage"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Rusty Cruiser"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Speed"].exists)
    }

    @MainActor
    func testLaunchPerformance() throws {
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
