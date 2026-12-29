//
//  ShoppingManiacUITests.swift
//  ShoppingManiacUITests
//
//  Created by Dmitry Matyushkin on 5/21/26.
//

import XCTest

final class ShoppingManiacUITests: XCTestCase {

    private enum Tab {
        static let shopping = "Shopping"
        static let goods = "Goods"
        static let stores = "Stores"
        static let categories = "Categories"
        static let about = "About"
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launchApp(additionalArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-UITestInMemoryStore", "-AppleLocale", "en_US"] + additionalArguments
        app.launch()
        return app
    }

    #if targetEnvironment(simulator)
    @MainActor
    private func withOpenSimulator(_ test: (XCUIApplication, XCUIHinge) -> Void) throws {
        guard #available(iOS 27.1, *), let hinge = XCUIDevice.shared.hinge else {
            throw XCTSkip("Requires a foldable simulator")
        }
        let originalAngle = hinge.angle
        defer { hinge.angle = originalAngle }
        hinge.angle = .pi
        test(launchApp(), hinge)
    }

    @MainActor
    private func foldAndGoBack(from detail: String, to list: String, in app: XCUIApplication, hinge: XCUIHinge) {
        waitForNavigationBar(detail, in: app)
        XCTAssertTrue(app.navigationBars[list].exists)

        hinge.angle = 0
        let back = app.buttons["Back"]
        XCTAssertTrue(back.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == 'Back'")).count, 1)
        XCTAssertTrue(app.navigationBars[detail].exists)
        XCTAssertFalse(app.navigationBars[list].exists)
        back.tap()
        waitForNavigationBar(list, in: app)
    }

    @MainActor
    func testBackAfterLaunchingOpenAndFoldingClosed() throws {
        try withOpenSimulator { app, hinge in
            let create = app.buttons["Create list"]
            XCTAssertTrue(create.waitForExistence(timeout: 5))
            XCTAssertFalse(app.staticTexts["Select a shopping list"].exists)
            create.tap()
            enterText("Groceries", into: "Shopping list name", in: app)
            app.buttons["Create"].tap()
            waitForNavigationBar("Groceries", in: app)
            createList(named: "Weekend", in: app)
            tapVisibleRow(named: "Groceries", in: app)
            foldAndGoBack(from: "Groceries", to: "Shopping lists", in: app, hinge: hinge)
            tapVisibleRow(named: "Weekend", in: app)
            waitForNavigationBar("Weekend", in: app)
        }
    }

    @MainActor
    func testOpenCategoryRefreshesAfterReassigningGood() throws {
        try withOpenSimulator { app, _ in
            openTab(Tab.goods, in: app)
            app.buttons["goods.addButton"].tap()
            enterText("Milk", into: "Good name", in: app)
            enterText("Dairy", into: "Category name", in: app)
            app.buttons["goodEditor.saveButton"].tap()
            waitForElementToDisappear(app.buttons["goodEditor.saveButton"])

            openTab(Tab.categories, in: app)
            tapVisibleRow(named: "Dairy", in: app)
            XCTAssertTrue(app.staticTexts["Milk"].waitForExistence(timeout: 5))

            openTab(Tab.goods, in: app)
            tapVisibleRow(named: "Milk", in: app)
            enterText("Fresh", into: "Category name", in: app, replacingExistingText: true)
            app.buttons["goodEditor.saveButton"].tap()
            waitForElementToDisappear(app.buttons["goodEditor.saveButton"])

            openTab(Tab.categories, in: app)
            waitForNavigationBar("Edit category", in: app)
            XCTAssertTrue(app.buttons["categoryEditor.saveButton"].wait(for: \.isEnabled, toEqual: true, timeout: 5))
            XCTAssertEqual(app.textFields["Category name"].value as? String, "Dairy")
            XCTAssertFalse(app.staticTexts["Milk"].exists)
            tapVisibleRow(named: "Fresh", in: app)
            XCTAssertTrue(app.staticTexts["Milk"].waitForExistence(timeout: 5))
        }
    }

    @MainActor
    func testCatalogBackAfterLaunchingOpenAndFoldingClosed() throws {
        try withOpenSimulator { app, hinge in
            openTab(Tab.goods, in: app)
            app.buttons["goods.addButton"].tap()
            enterText("Milk", into: "Good name", in: app)
            app.buttons["goodEditor.saveButton"].tap()
            tapVisibleRow(named: "Milk", in: app)
            foldAndGoBack(from: "Edit good", to: "Goods", in: app, hinge: hinge)
            XCTAssertTrue(row(named: "Milk", in: app).exists)
        }
    }
    #endif

    @MainActor
    func testLargeTextKeepsWeightAboveLongItemName() {
        let app = launchApp(additionalArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ])
        createList(named: "Groceries", in: app)
        app.buttons["shoppingList.addItemButton"].tap()
        let name = "Organic heirloom tomatoes from the local farmers market on Saturday"
        enterText(name, into: "Item name", in: app)
        enterText("2.5", into: "Amount", in: app)
        app.buttons["Unit, Quantity"].tap()
        app.buttons["Weight"].tap()
        app.switches["Is important"].tap()
        app.buttons["Add"].tap()

        let weight = app.staticTexts["Weight 2.5"]
        XCTAssertTrue(weight.waitForExistence(timeout: 5))
        XCTAssertTrue(weight.isHittable)
        XCTAssertLessThan(weight.frame.maxY, app.staticTexts[name].frame.minY)
        XCTAssertEqual(app.buttons[name].value as? String, "Not purchased, Important, Weight 2.5")
    }

    @MainActor
    func testSwitchingShoppingListsShowsOnlyTheSelectedListsItems() {
        let app = launchApp()

        func showLists() {
            let addList = app.buttons["shopping.addListButton"]
            if !addList.exists || !addList.isHittable {
                app.buttons["BackButton"].tap()
            }
            waitForNavigationBar("Shopping lists", in: app)
        }

        createList(named: "Weekend", in: app)
        app.buttons["shoppingList.addItemButton"].tap()
        enterText("Milk", into: "Item name", in: app)
        app.buttons["Add"].tap()
        XCTAssertTrue(app.staticTexts["Milk"].waitForExistence(timeout: 5))

        showLists()
        createList(named: "Office", in: app)
        XCTAssertTrue(app.staticTexts["No items"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Milk"].exists)

        showLists()
        tapVisibleRow(named: "Weekend", in: app)
        XCTAssertTrue(app.staticTexts["Milk"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testShoppingScreenCoversListItemEditDeleteAndShareMenu() throws {
        let app = launchApp()

        createList(named: "Weekend", in: app)
        addShoppingItem(named: "Milk",
                        store: "Market",
                        amount: "2",
                        price: "3.50",
                        isImportant: true,
                        rating: 3,
                        in: app)

        XCTAssertTrue(app.staticTexts["Market"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["Milk"].value as? String, "Not purchased, Important, Quantity 2, Price 3.5")

        enterText("milk", into: "Search", in: app)
        XCTAssertTrue(app.staticTexts["Milk"].waitForExistence(timeout: 5))
        enterText("", into: "Search", in: app, replacingExistingText: true)
        dismissSearch(in: app)

        app.staticTexts["Milk"].tap()
        editVisibleRow(named: "Milk", in: app)
        enterText("Bread", into: "Item name", in: app, replacingExistingText: true)
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Bread"].waitForExistence(timeout: 5))

        app.buttons["shoppingList.shareButton"].tap()
        let share = app.buttons["Share with file"]
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        share.tap()
        let close = app.buttons["header.closeButton"]
        XCTAssertTrue(close.waitForExistence(timeout: 10), "Expected the system share sheet")
        close.tap()
        waitForElementToDisappear(close)

        deleteVisibleRow(named: "Bread", in: app)
    }

    @MainActor
    func testCancellingDraftsAfterValidationDoesNotCreateRows() {
        let app = launchApp()
        waitForNavigationBar("Shopping lists", in: app)
        app.buttons["shopping.addListButton"].tap()
        enterText("Discarded", into: "Shopping list name", in: app)
        app.buttons["Cancel"].tap()
        waitForElementToDisappear(app.textFields["Shopping list name"])
        XCTAssertFalse(row(named: "Discarded", in: app).exists)

        createList(named: "Weekly", in: app)
        app.buttons["shoppingList.addItemButton"].tap()
        enterText("Bread", into: "Item name", in: app)
        enterText("1.2.3", into: "Amount", in: app)
        app.buttons["keyboard.dismiss"].tap()
        app.buttons["Add"].tap()
        XCTAssertTrue(app.staticTexts["Enter a valid amount."].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["Item name"].value as? String, "Bread")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["No items"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Bread"].exists)
    }

    @MainActor
    func testStoreSeparatesCategorizedAndUncategorizedItems() {
        let app = launchApp()
        openTab(Tab.goods, in: app)
        app.buttons["goods.addButton"].tap()
        enterText("Milk", into: "Good name", in: app)
        enterText("Dairy", into: "Category name", in: app)
        app.buttons["goodEditor.saveButton"].tap()
        XCTAssertTrue(row(named: "Milk", in: app).waitForExistence(timeout: 5))

        openTab(Tab.shopping, in: app)
        createList(named: "Friday", in: app)
        for name in ["Milk", "Soap"] {
            app.buttons["shoppingList.addItemButton"].tap()
            enterText(name, into: "Item name", in: app)
            if name == "Milk" {
                let suggestion = app.buttons.matching(NSPredicate(
                    format: "identifier BEGINSWITH 'catalog.suggestion.' AND label CONTAINS 'Dairy'"
                )).firstMatch
                XCTAssertTrue(suggestion.waitForExistence(timeout: 5))
                suggestion.tap()
            }
            enterText("Market", into: "Store name", in: app)
            app.buttons["Add"].tap()
            XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5))
        }

        let dairy = app.staticTexts["DAIRY"]
        let ungrouped = app.staticTexts["NO CATEGORY"]
        XCTAssertTrue(ungrouped.waitForExistence(timeout: 5))
        XCTAssertLessThan(dairy.frame.minY, app.staticTexts["Milk"].frame.minY)
        XCTAssertLessThan(app.staticTexts["Milk"].frame.minY, ungrouped.frame.minY)
        XCTAssertLessThan(ungrouped.frame.minY, app.staticTexts["Soap"].frame.minY)
        enterText("dairy", into: "Search", in: app)
        waitForElementToDisappear(app.staticTexts["Soap"])
        XCTAssertTrue(app.staticTexts["Milk"].exists)
        XCTAssertFalse(ungrouped.exists)
    }

    @MainActor
    func testDismissingKeyboardPreservesTextAndDecimalDrafts() {
        let app = launchApp()
        createList(named: "Weekly", in: app)
        app.buttons["shoppingList.addItemButton"].tap()

        let dismiss = app.buttons["keyboard.dismiss"]
        XCTAssertFalse(dismiss.exists)
        for (field, value) in [("Item name", "Milk"), ("Amount", "0.125"), ("Price", "12.345")] {
            enterText(value, into: field, in: app)
            XCTAssertTrue(dismiss.waitForExistence(timeout: 5))
            dismiss.tap()
            waitForElementToDisappear(dismiss)
            XCTAssertEqual(app.textFields[field].value as? String, value)
        }

        app.buttons["Add"].tap()
        XCTAssertTrue(app.staticTexts["Milk"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testGoodsScreenCoversAddSearchEditAndDelete() throws {
        let app = launchApp()

        openTab(Tab.goods, in: app)
        waitForNavigationBar("Goods", in: app)

        app.buttons["goods.addButton"].tap()
        enterText("Apples", into: "Good name", in: app)
        enterText("Fruit", into: "Category name", in: app)
        app.buttons["goodEditor.saveButton"].tap()
        XCTAssertTrue(row(named: "Apples", in: app).waitForExistence(timeout: 5))

        enterText("app", into: "Search", in: app)
        XCTAssertTrue(row(named: "Apples", in: app).waitForExistence(timeout: 5))

        enterText("", into: "Search", in: app, replacingExistingText: true)
        tapVisibleRow(named: "Apples", in: app)
        waitForNavigationBar("Edit good", in: app)
        enterText("Green apples", into: "Good name", in: app, replacingExistingText: true)
        enterText("Produce", into: "Category name", in: app, replacingExistingText: true)
        app.buttons["goodEditor.saveButton"].tap()
        waitForNavigationBar("Goods", in: app)
        XCTAssertTrue(row(named: "Green apples", in: app).waitForExistence(timeout: 5))

        deleteVisibleRow(named: "Green apples", in: app)
    }

    @MainActor
    func testCategoriesScreenCoversAddGoodsSearchEditAndDelete() throws {
        let app = launchApp()

        openTab(Tab.categories, in: app)
        waitForNavigationBar("Categories", in: app)

        app.buttons["categories.addButton"].tap()
        enterText("Breakfast", into: "Category name", in: app)
        addGood("Oats", toCategoryIn: app)
        XCTAssertTrue(app.staticTexts["Oats"].waitForExistence(timeout: 5))
        app.buttons["categoryEditor.saveButton"].tap()
        XCTAssertTrue(row(named: "Breakfast", in: app).waitForExistence(timeout: 5))

        enterText("break", into: "Search", in: app)
        XCTAssertTrue(row(named: "Breakfast", in: app).waitForExistence(timeout: 5))

        enterText("", into: "Search", in: app, replacingExistingText: true)
        tapVisibleRow(named: "Breakfast", in: app)
        waitForNavigationBar("Edit category", in: app)
        XCTAssertTrue(app.staticTexts["Oats"].waitForExistence(timeout: 5))
        addGood("Milk", toCategoryIn: app)
        XCTAssertTrue(app.staticTexts["Milk"].waitForExistence(timeout: 5))
        enterText("Morning food", into: "Category name", in: app, replacingExistingText: true)
        app.buttons["categoryEditor.saveButton"].tap()
        waitForNavigationBar("Categories", in: app)
        XCTAssertTrue(row(named: "Morning food", in: app).waitForExistence(timeout: 5))

        deleteVisibleRow(named: "Morning food", in: app)
    }

    @MainActor
    func testDuplicateCategoryKeepsEditorOpenAndPreservesGoods() {
        let app = launchApp()
        openTab(Tab.categories, in: app)
        waitForNavigationBar("Categories", in: app)

        let add = app.buttons["categories.addButton"]
        let save = app.buttons["categoryEditor.saveButton"]
        add.tap()
        enterText("Dairy", into: "Category name", in: app)
        addGood("Milk", toCategoryIn: app)
        save.tap()
        XCTAssertTrue(row(named: "Dairy", in: app).waitForExistence(timeout: 5))

        add.tap()
        enterText("dairy", into: "Category name", in: app)
        save.tap()
        let error = app.descendants(matching: .any)["catalog.saveError"]
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        XCTAssertTrue(save.exists)
        app.buttons["Cancel"].tap()

        tapVisibleRow(named: "Dairy", in: app)
        XCTAssertTrue(app.staticTexts["Milk"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testRemovedStoreCategoryCanBePickedAgainAtTheEndOfTheOrder() {
        let app = launchApp()

        func saveAndReopenStore() {
            app.buttons["storeEditor.saveButton"].tap()
            waitForElementToDisappear(app.buttons["storeEditor.saveButton"])
            let store = row(named: "Market", in: app)
            XCTAssertTrue(store.waitForExistence(timeout: 5))
            store.tap()
            XCTAssertTrue(app.navigationBars["Edit store"].waitForExistence(timeout: 5))
        }

        openTab(Tab.stores, in: app)
        waitForNavigationBar("Stores", in: app)
        app.buttons["stores.addButton"].tap()
        enterText("Market", into: "Store name", in: app)
        for name in ["Bakery", "Dairy"] {
            addCategory(name, toStoreIn: app)
            XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5))
        }
        saveAndReopenStore()

        let bakery = app.staticTexts["Bakery"]
        let dairy = app.staticTexts["Dairy"]
        XCTAssertTrue(dairy.waitForExistence(timeout: 5))
        XCTAssertLessThan(bakery.frame.minY, dairy.frame.minY)
        app.cells.containing(.staticText, identifier: "Bakery").firstMatch.swipeLeft()
        let delete = app.buttons["Delete"]
        if delete.waitForExistence(timeout: 2) { delete.tap() }
        XCTAssertTrue(bakery.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Reorder"].exists)

        app.buttons["storeEditor.addCategoryButton"].tap()
        enterText("Bak", into: "Category name", in: app)
        let suggestion = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'catalog.suggestion.' AND label == 'Bakery'"
        )).firstMatch
        XCTAssertTrue(suggestion.waitForExistence(timeout: 5))
        suggestion.tap()
        XCTAssertTrue(suggestion.waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.textFields["Category name"].value as? String, "Bakery")
        app.buttons["addCategoryToStore.saveButton"].tap()
        let reorder = app.buttons["Reorder"]
        XCTAssertTrue(reorder.waitForExistence(timeout: 5))
        reorder.tap()
        app.buttons["Done"].tap()
        XCTAssertTrue(reorder.waitForExistence(timeout: 5))
        saveAndReopenStore()

        XCTAssertTrue(bakery.waitForExistence(timeout: 5))
        XCTAssertLessThan(dairy.frame.minY, bakery.frame.minY)
        XCTAssertFalse(app.staticTexts["Bak"].exists)
    }

    @MainActor
    func testStoresScreenCoversAddCategoriesSearchEditAndDelete() throws {
        let app = launchApp()

        openTab(Tab.stores, in: app)
        waitForNavigationBar("Stores", in: app)

        app.buttons["stores.addButton"].tap()
        enterText("Corner Market", into: "Store name", in: app)
        addCategory("Dairy", toStoreIn: app)
        XCTAssertTrue(app.staticTexts["Dairy"].waitForExistence(timeout: 5))
        app.buttons["storeEditor.saveButton"].tap()
        XCTAssertTrue(row(named: "Corner Market", in: app).waitForExistence(timeout: 5))

        enterText("corner", into: "Search", in: app)
        XCTAssertTrue(row(named: "Corner Market", in: app).waitForExistence(timeout: 5))

        enterText("", into: "Search", in: app, replacingExistingText: true)
        tapVisibleRow(named: "Corner Market", in: app)
        waitForNavigationBar("Edit store", in: app)
        XCTAssertTrue(app.staticTexts["Dairy"].waitForExistence(timeout: 5))
        addCategory("Bakery", toStoreIn: app)
        XCTAssertTrue(app.staticTexts["Bakery"].waitForExistence(timeout: 5))
        enterText("City Market", into: "Store name", in: app, replacingExistingText: true)
        app.buttons["storeEditor.saveButton"].tap()
        waitForNavigationBar("Stores", in: app)
        XCTAssertTrue(row(named: "City Market", in: app).waitForExistence(timeout: 5))

        deleteVisibleRow(named: "City Market", in: app)
    }

    @MainActor
    func testAboutScreenCoversStaticContentAndBackupEmptyState() throws {
        let app = launchApp()

        openTab(Tab.about, in: app)
        XCTAssertTrue(app.staticTexts["Simple application to organize your shopping lists"].waitForExistence(timeout: 5))

        app.buttons["about.createBackupButton"].tap()
        let toast = app.buttons["Nothing to back up"]
        XCTAssertTrue(toast.waitForExistence(timeout: 5))
        toast.tap()
        XCTAssertTrue(toast.waitForNonExistence(timeout: 2))
    }

    @MainActor
    private func createList(named name: String, in app: XCUIApplication) {
        XCTAssertTrue(app.navigationBars["Shopping lists"].waitForExistence(timeout: 5))
        app.buttons["shopping.addListButton"].tap()

        enterText(name, into: "Shopping list name", in: app)
        app.buttons["Create"].tap()

        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5))
    }

    @MainActor
    private func addShoppingItem(named name: String,
                                 store: String,
                                 amount: String,
                                 price: String,
                                 isImportant: Bool,
                                 rating: Int,
                                 in app: XCUIApplication) {
        app.buttons["shoppingList.addItemButton"].tap()

        enterText(name, into: "Item name", in: app)
        enterText(store, into: "Store name", in: app)
        enterText(amount, into: "Amount", in: app, replacingExistingText: true)
        enterText(price, into: "Price", in: app, replacingExistingText: true)
        if isImportant {
            app.switches["Is important"].tap()
        }
        app.buttons["rating.star.\(rating)"].tap()
        app.buttons["Add"].tap()

        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5))
    }

    @MainActor
    private func addGood(_ name: String, toCategoryIn app: XCUIApplication) {
        app.buttons["categoryEditor.addGoodButton"].tap()
        enterText(name, into: "Good name", in: app)
        app.buttons["addGoodToCategory.saveButton"].tap()
    }

    @MainActor
    private func addCategory(_ name: String, toStoreIn app: XCUIApplication) {
        app.buttons["storeEditor.addCategoryButton"].tap()
        enterText(name, into: "Category name", in: app)
        app.buttons["addCategoryToStore.saveButton"].tap()
    }

    @MainActor
    private func openTab(_ title: String, in app: XCUIApplication) {
        // Vertical bars expose the same destinations as toolbar buttons.
        let tab = app.buttons[title]
        XCTAssertTrue(tab.waitForExistence(timeout: 5), "Missing tab \(title)")
        tab.tap()
    }

    @MainActor
    private func waitForNavigationBar(_ title: String, in app: XCUIApplication) {
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5), "Missing navigation title \(title)")
    }

    @MainActor
    private func enterText(_ text: String,
                           into fieldIdentifier: String,
                           in app: XCUIApplication,
                           replacingExistingText: Bool = false) {
        let field = fieldIdentifier == "Search" ? app.searchFields[fieldIdentifier] : app.textFields[fieldIdentifier]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "Missing text field \(fieldIdentifier)")
        if replacingExistingText {
            field.clearAndTypeText(text)
        } else {
            field.tap()
            field.typeText(text)
        }
    }

    /// A navigation link can expose either a button or a text descendant in its cell.
    @MainActor
    private func row(named name: String, in app: XCUIApplication) -> XCUIElement {
        app.cells.containing(.any, identifier: name).firstMatch
    }

    @MainActor
    private func tapVisibleRow(named name: String, in app: XCUIApplication) {
        let cell = row(named: name, in: app)
        XCTAssertTrue(cell.waitForExistence(timeout: 5), "Missing row \(name)")
        cell.tap()
    }

    @MainActor
    private func editVisibleRow(named name: String, in app: XCUIApplication) {
        revealSwipeActions(forRowNamed: name, in: app)
        let editButton = app.buttons["Edit"]
        XCTAssertTrue(editButton.waitForExistence(timeout: 2), "Missing Edit action for \(name)")
        editButton.tap()
    }

    @MainActor
    private func deleteVisibleRow(named name: String, in app: XCUIApplication) {
        revealSwipeActions(forRowNamed: name, in: app)
        let deleteButton = app.buttons["Delete"]
        XCTAssertTrue(deleteButton.waitForExistence(timeout: 2), "Missing Delete action for \(name)")
        deleteButton.tap()
        waitForElementToDisappear(row(named: name, in: app))
    }

    @MainActor
    private func revealSwipeActions(forRowNamed name: String, in app: XCUIApplication) {
        let cell = row(named: name, in: app)
        XCTAssertTrue(cell.waitForExistence(timeout: 5), "Missing row \(name)")
        cell.swipeLeft()
    }

    @MainActor
    private func dismissSearch(in app: XCUIApplication) {
        let closeButton = app.buttons["Close"]
        if closeButton.waitForExistence(timeout: 1) {
            closeButton.tap()
        }
    }

    @MainActor
    private func waitForElementToDisappear(_ element: XCUIElement) {
        let predicate = NSPredicate(format: "exists == false")
        expectation(for: predicate, evaluatedWith: element)
        waitForExpectations(timeout: 5)
    }
}

private extension XCUIElement {
    @MainActor
    func clearAndTypeText(_ text: String) {
        tap()

        let currentValue = value as? String ?? ""
        let placeholder = placeholderValue ?? ""
        if !currentValue.isEmpty && currentValue != placeholder {
            typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: currentValue.count))
        }

        if !text.isEmpty {
            typeText(text)
        }
    }
}
