import Foundation
import SwiftData
import Testing
@testable import ShoppingManiac

@MainActor
struct ShoppingDataStoreTests {
    private let store: ShoppingDataStore

    init() throws {
        store = ShoppingDataStore(modelContainer: try makeInMemoryContainer())
    }

    @Test("Lists have distinct IDs, sort newest first and disappear after removal")
    func shoppingListLifecycle() async throws {
        let old = try await store.addShoppingList(name: " Old ", date: Date(timeIntervalSince1970: 1))
        let newer = try await store.addShoppingList(name: "New", date: Date(timeIntervalSince1970: 2))

        #expect(old.id != newer.id)
        #expect(try await store.getShoppingLists().map(\.name) == ["New", "Old"])

        try await store.removeShoppingList(newer)
        #expect(try await store.getShoppingLists() == [old])
    }

    @Test("Shopping items retain their identity and purchase state when edited")
    func shoppingListItemLifecycle() async throws {
        let list = try await store.addShoppingList(name: "Groceries", date: Date())
        _ = try await store.saveCategory(item: nil, name: "Dairy", goods: [.init(name: "Milk")])
        _ = try await store.saveStore(item: nil, name: "Market", categories: [.init(name: "Dairy")])

        try await store.addShoppingListItem(list: list, details: ShoppingListItemDetails(
            name: " Milk ", amount: 2, store: " Market ", isWeight: false,
            price: 3, isImportant: true, isPurchased: false, rating: 4
        ))
        let item = try #require(try await store.getShoppingListItems(list: list).first)
        #expect(item.title == "Milk")
        #expect(item.store == "Market")
        #expect(item.category == "Dairy")
        #expect(item.categoryStoreOrder == 0)
        #expect(item.amount == 2)
        #expect(item.price == 3)
        #expect(item.isImportant)
        #expect(item.rating == 4)
        #expect(!item.isPurchased)

        try await store.togglePurchasedShoppingListItem(item: item)
        try await store.editShoppingListItem(item: item, details: ShoppingListItemDetails(
            name: "Cheese", amount: 0.125, store: "", isWeight: true,
            price: 8.25, isImportant: false, isPurchased: false, rating: 2
        ))
        let edited = try #require(try await store.getShoppingListItems(list: list).first)
        #expect(edited.id == item.id)
        #expect(edited.title == "Cheese")
        #expect(edited.store.isEmpty)
        #expect(edited.amount == 0.125)
        #expect(edited.price == 8.25)
        #expect(edited.isWeight)
        #expect(!edited.isImportant)
        #expect(edited.rating == 2)
        #expect(edited.isPurchased)

        try await store.removeShoppingListItem(item: edited)
        #expect(try await store.getShoppingListItems(list: list).isEmpty)
    }

    @Test("Goods can be searched, edited, categorized and removed")
    func goodsLifecycle() async throws {
        let milk = try await store.saveGood(item: nil, name: " Milk ", category: " Dairy ")
        let bread = try await store.saveGood(item: nil, name: "Bread", category: "")

        #expect(milk.name == "Milk")
        #expect(milk.category == "Dairy")
        #expect(try await store.getGoods(search: "mil") == [milk])

        let edited = try await store.saveGood(item: milk, name: "Cheese", category: "")
        #expect(edited.id == milk.id)
        #expect(edited.name == "Cheese")
        #expect(edited.category.isEmpty)

        try await store.removeGood(item: edited)
        #expect(try await store.getGoods(search: "") == [bread])
    }

    @Test("Saving a category normalizes and deduplicates new goods")
    func categoriesLifecycle() async throws {
        let category = try await store.saveCategory(item: nil, name: " Dairy ", goods: [])
        let edited = try await store.saveCategory(
            item: category,
            name: "Fresh Dairy",
            goods: ["Milk", " milk ", "", "Cheese"].map { CatalogSelection(name: $0) }
        )
        let goods = try await store.getCategoryGoods(item: edited)

        #expect(edited.id == category.id)
        #expect(edited.name == "Fresh Dairy")
        #expect(goods.map(\.name) == ["Cheese", "Milk"])
        #expect(try await store.getCategories(search: "fresh") == [edited])

        try await store.removeCategory(item: edited)
        #expect(try await store.getCategories(search: "").isEmpty)
    }

    @Test("Saving a store preserves the order of unique categories")
    func storesLifecycle() async throws {
        let market = try await store.saveStore(item: nil, name: " Market ", categories: [])
        let edited = try await store.saveStore(
            item: market,
            name: "Main Market",
            categories: ["Produce", " produce ", "", "Dairy"].map { CatalogSelection(name: $0) }
        )
        let categories = try await store.getStoreCategories(item: edited)

        #expect(edited.id == market.id)
        #expect(edited.name == "Main Market")
        #expect(categories.map(\.name) == ["Produce", "Dairy"])
        #expect(try await store.getStores(search: "main") == [edited])

        try await store.removeStore(item: edited)
        #expect(try await store.getStores(search: "").isEmpty)
    }

    @Test("Equal names keep separate IDs and renaming a good updates only its linked item")
    func collidingNamesUsePersistentIDs() async throws {
        let context = ModelContext(store.modelContainer)
        let list = ShoppingList(name: "Groceries")
        context.insert(list)
        context.insert(ShoppingList(name: list.name))
        for _ in 0..<2 {
            let item = ShoppingListItem()
            let good = Good(name: "Milk")
            context.insert(item)
            context.insert(good)
            context.insert(Category(name: "Dairy"))
            context.insert(Store(name: "Market"))
            item.list = list
            item.good = good
        }
        try context.save()

        let lists = try await store.getShoppingLists()
        let listID = ShoppingDataStore.persistentIDString(list)
        let parent = try #require(lists.first { $0.id == listID })
        let items = try await store.getShoppingListItems(list: parent)
        let goods = try await store.getGoods(search: "")
        let categories = try await store.getCategories(search: "")
        let stores = try await store.getStores(search: "")

        #expect(Set(lists.map(\.id)).count == 2)
        #expect(Set(items.map(\.id)).count == 2)
        #expect(Set(goods.map(\.id)).count == 2)
        #expect(Set(categories.map(\.id)).count == 2)
        #expect(Set(stores.map(\.id)).count == 2)
        #expect(items.map(\.title) == ["Milk", "Milk"])

        let linkedItem = try #require(list.items?.first)
        let linkedGood = try #require(linkedItem.good)
        let goodID = ShoppingDataStore.persistentIDString(linkedGood)
        let itemID = ShoppingDataStore.persistentIDString(linkedItem)
        let good = try #require(goods.first { $0.id == goodID })
        let renamed = try await store.saveGood(item: good, name: "Oat Milk", category: "")
        #expect(renamed.id == good.id)
        let updated = try await store.getShoppingListItems(list: parent)
        #expect(updated.first { $0.id == itemID }?.title == "Oat Milk")
        #expect(updated.map(\.title).sorted() == ["Milk", "Oat Milk"])
    }

    @Test("Missing lists reject deletion, lookup and item insertion")
    func shoppingListErrors() async {
        let missing = makeList(id: "missing")
        await #expect(throws: ShoppingError.unableToGetShoppingList) {
            try await store.removeShoppingList(missing)
        }
        await #expect(throws: ShoppingError.unableToGetShoppingList) {
            try await store.getShoppingListItems(list: missing)
        }
        await #expect(throws: ShoppingError.unableToGetShoppingList) {
            try await store.addShoppingListItem(list: missing, details: details())
        }
    }

    @Test("A blank item name leaves the list empty")
    func invalidItemName() async throws {
        let list = try await store.addShoppingList(name: "Groceries", date: Date())
        await #expect(throws: ShoppingError.invalidShoppingItemName) {
            try await store.addShoppingListItem(list: list, details: details(name: "   "))
        }
        #expect(try await store.getShoppingListItems(list: list).isEmpty)
    }

    @Test("Missing items reject edits, deletion and purchase changes")
    func shoppingListItemErrors() async {
        let missing = makeShoppingItem(id: "missing")
        await #expect(throws: ShoppingError.unableToGetShoppingItem) {
            try await store.editShoppingListItem(item: missing, details: details())
        }
        await #expect(throws: ShoppingError.unableToGetShoppingItem) {
            try await store.removeShoppingListItem(item: missing)
        }
        await #expect(throws: ShoppingError.unableToGetShoppingItem) {
            try await store.togglePurchasedShoppingListItem(item: missing)
        }
    }

    @Test("Good operations reject blank names and missing records")
    func goodErrors() async {
        let missing = GoodsItemModel(id: "missing", name: "Missing", category: "")
        await #expect(throws: ShoppingError.unableToCreateGood) {
            try await store.saveGood(item: nil, name: "   ", category: "")
        }
        await #expect(throws: ShoppingError.unableToGetGood) {
            try await store.saveGood(item: missing, name: "Milk", category: "")
        }
        await #expect(throws: ShoppingError.unableToGetGood) {
            try await store.removeGood(item: missing)
        }
    }

    @Test("Category operations reject blank names and missing records")
    func categoryErrors() async {
        let missing = CategoriesItemModel(id: "missing", name: "Missing")
        await #expect(throws: ShoppingError.unableToCreateCategory) {
            try await store.saveCategory(item: nil, name: "   ", goods: [])
        }
        await #expect(throws: ShoppingError.unableToGetCategory) {
            try await store.saveCategory(item: missing, name: "Dairy", goods: [.init(name: "Milk")])
        }
        await #expect(throws: ShoppingError.unableToGetCategory) {
            try await store.removeCategory(item: missing)
        }
        await #expect(throws: ShoppingError.unableToGetCategory) {
            try await store.getCategoryGoods(item: missing)
        }
    }

    @Test("Store operations reject blank names and missing records")
    func storeErrors() async {
        let missing = StoresItemModel(id: "missing", name: "Missing")
        await #expect(throws: ShoppingError.unableToCreateStore) {
            try await store.saveStore(item: nil, name: "   ", categories: [])
        }
        await #expect(throws: ShoppingError.unableToGetStore) {
            try await store.saveStore(item: missing, name: "Market", categories: [.init(name: "Dairy")])
        }
        await #expect(throws: ShoppingError.unableToGetStore) {
            try await store.removeStore(item: missing)
        }
        await #expect(throws: ShoppingError.unableToGetStore) {
            try await store.getStoreCategories(item: missing)
        }
    }

    @Test("Removing catalog entries preserves existing shopping list history")
    func catalogSoftDeletesPreserveShoppingListHistory() async throws {
        let list = try await store.addShoppingList(name: "Groceries", date: Date())
        let market = try await store.saveStore(item: nil, name: "Market", categories: [])
        let dairy = try await store.saveCategory(item: nil, name: "Dairy", goods: [])
        let milk = try await store.saveGood(item: nil, name: "Milk", category: dairy.name)
        try await store.addShoppingListItem(list: list, details: details(name: milk.name, store: market.name, rating: 3))

        try await store.removeGood(item: milk)
        try await store.removeStore(item: market)
        try await store.removeCategory(item: dairy)

        let item = try #require(try await store.getShoppingListItems(list: list).first)
        #expect(item.title == "Milk")
        #expect(item.store == "Market")
        #expect(item.category == "Dairy")
        #expect(item.rating == 3)
        #expect(try await store.getGoods(search: "").isEmpty)
        #expect(try await store.getStores(search: "").isEmpty)
        #expect(try await store.getCategories(search: "").isEmpty)
    }

    @Test("Ratings belong to individual items even when they share one good")
    func shoppingListItemRatingsArePerItem() async throws {
        let list = try await store.addShoppingList(name: "Groceries", date: Date())
        for rating in [1, 5] {
            try await store.addShoppingListItem(list: list, details: details(rating: rating))
        }
        let ratings = try await store.getShoppingListItems(list: list).map(\.rating).sorted()
        #expect(ratings == [1, 5])
    }

    @Test("A file-backed store reopens through the migration plan")
    static func fileBackedStoreUsesMigrationPlan() async throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "ShoppingManiac.sqlite")

        let list: ShoppingListModel
        do {
            let store = ShoppingDataStore(modelContainer: try makeFileBackedContainer(url: url))
            list = try await store.addShoppingList(name: "Disk", date: Date(timeIntervalSince1970: 1))
        }

        let reopened = ShoppingDataStore(modelContainer: try makeFileBackedContainer(url: url))
        #expect(try await reopened.getShoppingLists() == [list])
    }

    private func details(name: String = "Milk", store: String = "", rating: Int = 0) -> ShoppingListItemDetails {
        ShoppingListItemDetails(
            name: name, amount: 1, store: store, isWeight: false,
            price: 2, isImportant: false, isPurchased: false, rating: rating
        )
    }
}
