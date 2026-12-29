import XCTest

final class ShoppingSuggestionsUITests: XCTestCase {
    @MainActor
    func testSuggestionsAppearBelowFocusedFieldAndApplyOnTap() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-UITestInMemoryStore", "-AppleLocale", "en_US"]
        app.launch()

        func enter(_ text: String, into title: String) {
            let field = app.textFields[title]
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.tap()
            field.typeText(text)
        }

        let createList = app.buttons["shopping.addListButton"]
        XCTAssertTrue(createList.waitForExistence(timeout: 5))
        createList.tap()
        enter("Weekly", into: "Shopping list name")
        app.buttons["Create"].tap()
        let addItem = app.buttons["shoppingList.addItemButton"]
        XCTAssertTrue(addItem.waitForExistence(timeout: 5))
        addItem.tap()
        enter("Milk", into: "Item name")
        enter("Market", into: "Store name")
        app.buttons["Add"].tap()
        XCTAssertTrue(app.staticTexts["Milk"].waitForExistence(timeout: 5))

        addItem.tap()
        for (field, query, expected) in [("Item name", "Milk", "Milk"), ("Store name", "Mar", "Market")] {
            enter(query, into: field)
            let suggestion = app.buttons.matching(NSPredicate(
                format: "identifier BEGINSWITH 'catalog.suggestion.' AND label CONTAINS %@", expected
            )).firstMatch
            XCTAssertTrue(suggestion.waitForExistence(timeout: 5))
            XCTAssertTrue(suggestion.isHittable)
            XCTAssertGreaterThanOrEqual(suggestion.frame.minY, app.textFields[field].frame.maxY)
            suggestion.tap()
            XCTAssertTrue(suggestion.waitForNonExistence(timeout: 5))
            XCTAssertTrue(app.buttons["keyboard.dismiss"].waitForNonExistence(timeout: 5))
            XCTAssertEqual(app.textFields[field].value as? String, expected)
        }
        app.buttons["Add"].tap()
        XCTAssertTrue(app.textFields["Item name"].waitForNonExistence(timeout: 5))
    }
}
