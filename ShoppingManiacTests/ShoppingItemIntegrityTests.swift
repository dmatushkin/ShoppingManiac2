import Foundation
import SwiftData
import Testing
@testable import ShoppingManiac

@MainActor
struct ShoppingItemIntegrityTests {
    private let container: ModelContainer
    private let store: ShoppingDataStore

    init() throws {
        container = try makeInMemoryContainer()
        store = ShoppingDataStore(modelContainer: container)
    }

    private func details(
        name: String = "Milk", shop: String = "Market", amount: Decimal = 1, price: Decimal = 2,
        goodID: String? = nil, storeID: String? = nil
    ) -> ShoppingListItemDetails {
        ShoppingListItemDetails(
            name: name, amount: amount, store: shop, isWeight: false, price: price,
            isImportant: false, isPurchased: false, rating: 0, goodID: goodID, storeID: storeID
        )
    }

    @Test("Quantity-only edits preserve a concurrent price, rating, unit, importance and purchase change")
    func independentEdits() async throws {
        let list = try await store.addShoppingList(name: "Weekly", date: Date())
        try await store.addShoppingListItem(list: list, details: details())
        let original = try #require(try await store.getShoppingListItems(list: list).first)
        let first = ShoppingListItemDetails(
            name: "Milk", amount: 1, store: "Market", isWeight: true, price: 10,
            isImportant: true, isPurchased: false, rating: 4
        )
        try await store.editShoppingListItem(item: original, details: first)
        try await store.togglePurchasedShoppingListItem(item: original)
        try await store.editShoppingListItem(item: original, details: details(amount: 3))
        let result = try #require(try await store.getShoppingListItems(list: list).first)
        #expect(result.amount == 3)
        #expect(result.price == 10)
        #expect(result.rating == 4)
        #expect(result.isWeight && result.isImportant && result.isPurchased)
    }

    @Test("Competing edits roll back all fields and new links, identical edits succeed")
    func conflictingEdits() async throws {
        let list = try await store.addShoppingList(name: "Weekly", date: Date())
        try await store.addShoppingListItem(list: list, details: details())
        let original = try #require(try await store.getShoppingListItems(list: list).first)
        for _ in 0..<2 {
            try await store.editShoppingListItem(item: original, details: details(price: 10))
        }
        await #expect(throws: ShoppingError.itemChanged) {
            try await store.editShoppingListItem(item: original, details: details(name: "Tea", amount: 4, price: 11))
        }
        let current = try #require(try await store.getShoppingListItems(list: list).first)
        #expect(current.amount == 1)
        #expect(current.price == 10)
        #expect(current.title == "Milk")
        #expect(try await store.getGoods(search: "Tea").isEmpty)

        try await store.editShoppingListItem(item: original, details: details(name: "Coffee", shop: "Shop"))
        await #expect(throws: ShoppingError.itemChanged) {
            try await store.editShoppingListItem(item: original, details: details(name: "Water"))
        }
        await #expect(throws: ShoppingError.itemChanged) {
            try await store.editShoppingListItem(item: original, details: details(shop: "Mall"))
        }
        let updated = try #require(try await store.getShoppingListItems(list: list).first)
        #expect(updated.title == "Coffee")
        #expect(updated.store == "Shop")
        #expect(updated.price == 10)
    }

    @Test("The selected good and store survive same-name ambiguity, replacement and rename")
    func explicitSelections() async throws {
        let context = ModelContext(container)
        for category in ["Dairy", "Vegan"] {
            let group = Category(name: category)
            context.insert(group)
            context.insert(Good(name: "Milk", category: group))
            context.insert(Store(name: "Market"))
        }
        try context.save()
        let list = try await store.addShoppingList(name: "Weekly", date: Date())
        let goods = try await store.getGoods(search: "Milk")
        let shops = try await store.getStores(search: "Market")
        try #require(goods.count == 2 && shops.count == 2)
        await #expect(throws: ShoppingError.ambiguousName("Milk")) {
            try await store.addShoppingListItem(list: list, details: details())
        }
        await #expect(throws: ShoppingError.ambiguousName("Market")) {
            try await store.addShoppingListItem(list: list, details: details(goodID: goods[0].id))
        }
        await #expect(throws: ShoppingError.ambiguousName("Milk")) {
            try await store.saveCategory(item: nil, name: "New", goods: [.init(name: "Milk")])
        }
        #expect(try await store.getShoppingListItems(list: list).isEmpty)
        let first = details(goodID: goods[0].id, storeID: shops[0].id)
        try await store.addShoppingListItem(list: list, details: first)
        let original = try #require(try await store.getShoppingListItems(list: list).first)
        #expect(original.goodID == first.goodID && original.storeID == first.storeID)

        let other = details(goodID: goods[1].id, storeID: shops[1].id)
        _ = try await store.saveGood(item: goods[1], name: "Whole Milk", category: goods[1].category)
        _ = try await store.saveStore(item: shops[1], name: "Corner Market", categories: [])
        try await store.editShoppingListItem(item: original, details: other)
        let result = try #require(try await store.getShoppingListItems(list: list).first)
        #expect(result.goodID == other.goodID && result.storeID == other.storeID)
        #expect(result.title == "Whole Milk")
        #expect(result.category == goods[1].category)
        #expect(result.store == "Corner Market")

        try await store.removeStore(item: shops[0])
        await #expect(throws: ShoppingError.unableToGetStore) {
            try await store.addShoppingListItem(list: list, details: first)
        }
        try await store.removeGood(item: goods[0])
        await #expect(throws: ShoppingError.unableToGetGood) {
            try await store.addShoppingListItem(list: list, details: first)
        }
        #expect(try await store.getShoppingListItems(list: list).count == 1)
    }

    @Test("Store edits retain deleted categories in their historical positions")
    func historicalOrder() async throws {
        let list = try await store.addShoppingList(name: "Weekly", date: Date())
        for (group, product) in [("Dairy", "Milk"), ("Fruit", "Pear"), ("Bakery", "Bread")] {
            _ = try await store.saveCategory(item: nil, name: group, goods: [.init(name: product)])
        }
        let market = try await store.saveStore(
            item: nil, name: "Market", categories: ["Dairy", "Fruit", "Bakery"].map { .init(name: $0) }
        )
        for name in ["Milk", "Pear", "Bread"] {
            try await store.addShoppingListItem(list: list, details: details(name: name))
        }
        let dairy = try #require(try await store.getStoreCategories(item: market).first)
        try await store.removeCategory(item: dairy)
        let remaining = try await store.getStoreCategories(item: market).map { CatalogSelection($0) }
        let renamed = try await store.saveStore(item: market, name: "Local", categories: remaining)
        let afterRename = try await store.getShoppingListItems(list: list).sorted { $0.title < $1.title }
        #expect(afterRename.map(\.categoryStoreOrder) == [2, 0, 1])
        _ = try await store.saveStore(item: renamed, name: renamed.name, categories: remaining.reversed())
        let afterReorder = try await store.getShoppingListItems(list: list).sorted { $0.title < $1.title }
        #expect(afterReorder.map(\.categoryStoreOrder) == [1, 0, 2])
    }
}
