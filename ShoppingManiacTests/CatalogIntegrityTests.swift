import Foundation
import SwiftData
import Testing
@testable import ShoppingManiac

@MainActor
struct CatalogIntegrityTests {
    @Test("Adding an existing name cannot overwrite the catalog")
    func duplicateCreation() async throws {
        let store = ShoppingDataStore(modelContainer: try makeInMemoryContainer())
        let dairy = try await store.saveCategory(item: nil, name: "Dairy", goods: [.init(name: "Milk")])
        let market = try await store.saveStore(item: nil, name: "Market", categories: [.init(name: "Dairy"), .init(name: "Produce")])

        await #expect(throws: ShoppingError.duplicateName("dairy")) {
            try await store.saveCategory(item: nil, name: " dairy ", goods: [])
        }
        await #expect(throws: ShoppingError.duplicateName("MARKET")) {
            try await store.saveStore(item: nil, name: "MARKET", categories: [])
        }
        await #expect(throws: ShoppingError.duplicateName("milk")) {
            try await store.saveGood(item: nil, name: "milk", category: "")
        }

        #expect(try await store.getCategoryGoods(item: dairy).map(\.name) == ["Milk"])
        #expect(try await store.getStoreCategories(item: market).map(\.name) == ["Dairy", "Produce"])
    }

    @Test("Renaming preserves distinct same-name members and their order")
    func sameNameMembers() async throws {
        let container = try makeInMemoryContainer()
        let context = ModelContext(container)
        let fruit = Category(name: "Fruit")
        let market = Store(name: "Market")
        context.insert(fruit)
        context.insert(market)
        for index in 0..<2 {
            context.insert(Good(name: "Pears", category: fruit))
            let category = Category(name: "Baking")
            context.insert(category)
            context.insert(CategoryStoreOrder(order: index, category: category, store: market))
        }
        try context.save()
        let store = ShoppingDataStore(modelContainer: container)
        let category = try #require(try await store.getCategories(search: "Fruit").first)
        let shop = try #require(try await store.getStores(search: "").first)
        let goods = try await store.getCategoryGoods(item: category)
        let categories = try await store.getStoreCategories(item: shop)
        #expect(goods.count == 2)
        #expect(categories.count == 2)
        let renamed = try await store.saveCategory(item: category, name: "Fresh", goods: goods.map {
            CatalogSelection(id: $0.id, name: $0.name)
        })
        let reordered = try await store.saveStore(item: shop, name: "Supermarket", categories: categories.reversed().map {
            CatalogSelection(id: $0.id, name: $0.name)
        })
        let newGoods = try await store.getCategoryGoods(item: renamed)
        #expect(Set(newGoods.map(\.id)) == Set(goods.map(\.id)))
        #expect(try await store.getStoreCategories(item: reordered).map(\.id) == Array(categories.map(\.id).reversed()))
    }

    @Test("A missing selection rolls back the rename and preserves links")
    func staleSelection() async throws {
        let store = ShoppingDataStore(modelContainer: try makeInMemoryContainer())
        let category = try await store.saveCategory(item: nil, name: "Fruit", goods: [.init(name: "Pears")])
        await #expect(throws: ShoppingError.unableToGetGood) {
            try await store.saveCategory(item: category, name: "Renamed", goods: [.init(id: "missing", name: "Pears")])
        }
        #expect(try await store.getCategories(search: "").map(\.name) == ["Fruit"])
        #expect(try await store.getCategoryGoods(item: category).map(\.name) == ["Pears"])
    }

    @Test("A stale category cannot reclaim goods moved elsewhere")
    func reassignedGoods() async throws {
        let store = ShoppingDataStore(modelContainer: try makeInMemoryContainer())
        let fruit = try await store.saveCategory(item: nil, name: "Fruit", goods: [.init(name: "Pears")])
        let pears = try #require(try await store.getCategoryGoods(item: fruit).first)
        _ = try await store.saveGood(item: pears, name: pears.name, category: "Produce")

        await #expect(throws: ShoppingError.membershipChanged) {
            try await store.saveCategory(
                item: fruit, name: "Fresh", goods: [.init(id: pears.id, name: pears.name)], expectedGoodIDs: [pears.id]
            )
        }
        #expect(try await store.getCategoryGoods(item: fruit).isEmpty)
        #expect(try await store.getGoods(search: "Pears").first?.category == "Produce")
        #expect(try await store.getCategories(search: "Fruit") == [fruit])
    }

    @Test("Deleting a category preserves list history and allows reassignment to a new category with the same name")
    func reassignRecreatedCategory() async throws {
        let store = ShoppingDataStore(modelContainer: try makeInMemoryContainer())
        let original = try await store.saveCategory(item: nil, name: "Dairy", goods: [.init(name: "Milk")])
        let list = try await store.addShoppingList(name: "Groceries", date: Date())
        try await store.addShoppingListItem(list: list, details: details(named: "Milk"))

        try await store.removeCategory(item: original)
        let good = try #require(try await store.getGoods(search: "Milk").first)
        #expect(good.category.isEmpty)
        let renamed = try await store.saveGood(item: good, name: "Whole Milk", category: good.category)
        #expect(renamed.category.isEmpty)
        #expect(try await store.getShoppingListItems(list: list).first?.category == "Dairy")
        #expect(try await store.getCategories(search: "").isEmpty)

        let replacement = try await store.saveCategory(item: nil, name: "Dairy", goods: [])
        #expect(replacement.id != original.id)
        let reassigned = try await store.saveGood(item: renamed, name: renamed.name, category: " dairy ")
        #expect(reassigned.category == "Dairy")
        #expect(try await store.getCategoryGoods(item: replacement).map(\.id) == [good.id])
    }

    @Test("Removing either the item or its list invalidates stale item snapshots")
    func removedSnapshots() async throws {
        let store = ShoppingDataStore(modelContainer: try makeInMemoryContainer())
        let list = try await store.addShoppingList(name: "Groceries", date: Date())
        for name in ["Milk", "Bread"] {
            try await store.addShoppingListItem(list: list, details: details(named: name))
        }
        let items = try await store.getShoppingListItems(list: list)
        try #require(items.count == 2)

        try await store.removeShoppingListItem(item: items[0])
        await #expect(throws: ShoppingError.unableToGetShoppingItem) {
            try await store.togglePurchasedShoppingListItem(item: items[0])
        }
        try await store.removeShoppingList(list)
        await #expect(throws: ShoppingError.unableToGetShoppingList) {
            try await store.getShoppingListItems(list: list)
        }
        await #expect(throws: ShoppingError.unableToGetShoppingList) {
            try await store.addShoppingListItem(list: list, details: details(named: "Cheese"))
        }
        await #expect(throws: ShoppingError.unableToGetShoppingItem) {
            try await store.editShoppingListItem(item: items[1], details: details(named: "Cheese"))
        }
        await #expect(throws: ShoppingError.unableToGetShoppingItem) {
            try await store.togglePurchasedShoppingListItem(item: items[1])
        }
        await #expect(throws: ShoppingError.unableToGetShoppingItem) {
            try await store.removeShoppingListItem(item: items[1])
        }
        #expect(try await store.getGoods(search: "Cheese").isEmpty)
    }

    @Test("Unchanged fields preserve links renamed or reassigned in another tab")
    func staleEditorKeepsCurrentLinks() async throws {
        let store = ShoppingDataStore(modelContainer: try makeInMemoryContainer())
        let list = try await store.addShoppingList(name: "Weekly", date: Date())
        let good = try await store.saveGood(item: nil, name: "Milk", category: "Dairy")
        let shop = try await store.saveStore(item: nil, name: "Market", categories: [])
        let details = ShoppingListItemDetails(
            name: good.name, amount: 1, store: shop.name, isWeight: false,
            price: 2, isImportant: false, isPurchased: false, rating: 0
        )
        try await store.addShoppingListItem(list: list, details: details)
        let item = try #require(try await store.getShoppingListItems(list: list).first)

        _ = try await store.saveCategory(item: nil, name: "Chilled", goods: [CatalogSelection(good)])
        _ = try await store.saveGood(item: good, name: "Whole Milk", category: good.category)
        _ = try await store.saveStore(item: shop, name: "Corner Market", categories: [])
        try await store.editShoppingListItem(item: item, details: details)

        let saved = try #require(try await store.getShoppingListItems(list: list).first)
        #expect(saved.title == "Whole Milk")
        #expect(saved.store == "Corner Market")
        #expect(saved.category == "Chilled")
        #expect(try await store.getGoods(search: "").map(\.id) == [good.id])
        #expect(try await store.getStores(search: "").map(\.id) == [shop.id])
    }

    @Test("An unchanged list retains the same identifier across repeated reads")
    func stableIdentity() async throws {
        let store = ShoppingDataStore(modelContainer: try makeInMemoryContainer())
        let list = try await store.addShoppingList(name: "Groceries", date: Date())
        for _ in 0..<26 {
            #expect(try await store.getShoppingLists().first?.id == list.id)
        }
    }

    private func details(named name: String) -> ShoppingListItemDetails {
        ShoppingListItemDetails(
            name: name, amount: 1, store: "", isWeight: false,
            price: 2, isImportant: false, isPurchased: false, rating: 0
        )
    }
}
