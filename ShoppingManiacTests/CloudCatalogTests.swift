import Foundation
import SwiftData
import Testing
@testable import ShoppingManiac

@MainActor
struct CloudCatalogTests {
    @Test("Editing store categories keeps the positions of pending and retired links")
    func pendingCategories() async throws {
        let container = try makeInMemoryContainer()
        let seed = ModelContext(container)
        let market = Store(name: "Market")
        let retired = Category(name: "Retired", isRemoved: true)
        let pending = CategoryStoreOrder(order: 0, store: market)
        seed.insert(market)
        seed.insert(retired)
        seed.insert(pending)
        seed.insert(CategoryStoreOrder(order: 2, category: retired, store: market))
        try seed.save()

        let store = ShoppingDataStore(modelContainer: container)
        let shop = try #require(try await store.getStores(search: "").first)
        #expect(try await store.getStoreCategories(item: shop).isEmpty)
        _ = try await store.saveStore(
            item: shop, name: shop.name, categories: [.init(name: "Fruit"), .init(name: "Dairy")], expectedCategoryIDs: []
        )

        let context = ModelContext(container)
        let rows = try context.fetch(FetchDescriptor<CategoryStoreOrder>(sortBy: [SortDescriptor(\.order)]))
        #expect(rows.map(\.order) == [0, 1, 2, 3])
        #expect(rows.map { $0.category?.name } == [nil, "Fruit", "Retired", "Dairy"])
        let first = try #require(rows.first)
        #expect(first.persistentModelID == pending.persistentModelID)

        let bakery = Category(name: "Bakery")
        context.insert(bakery)
        first.category = bakery
        try context.save()
        #expect(try await store.getStoreCategories(item: shop).map(\.name) == ["Bakery", "Fruit", "Dairy"])
    }

    @Test("Duplicate links use the earliest position and keep that link when reordered")
    func duplicateCategories() async throws {
        let container = try makeInMemoryContainer()
        let seed = ModelContext(container)
        let market = Store(name: "Market")
        let dairy = Category(name: "Dairy")
        let fruit = Category(name: "Fruit")
        let earliest = CategoryStoreOrder(order: 1, category: dairy, store: market)
        seed.insert(market)
        seed.insert(dairy)
        seed.insert(fruit)
        seed.insert(CategoryStoreOrder(order: 5, category: dairy, store: market))
        seed.insert(CategoryStoreOrder(order: 3, category: fruit, store: market))
        seed.insert(earliest)
        try seed.save()

        let store = ShoppingDataStore(modelContainer: container)
        let shop = try #require(try await store.getStores(search: "").first)
        let categories = try await store.getStoreCategories(item: shop)
        #expect(categories.map(\.name) == ["Dairy", "Fruit"])
        _ = try await store.saveStore(
            item: shop, name: shop.name, categories: categories.reversed().map { CatalogSelection($0) },
            expectedCategoryIDs: categories.map(\.id)
        )

        let context = ModelContext(container)
        let rows = try context.fetch(FetchDescriptor<CategoryStoreOrder>(sortBy: [SortDescriptor(\.order)]))
        #expect(rows.map { $0.category?.name } == ["Fruit", "Dairy"])
        #expect(rows.last?.persistentModelID == earliest.persistentModelID)
    }

    @Test("List items ignore pending stores and use the earliest matching position")
    func pendingStores() async throws {
        let container = try makeInMemoryContainer()
        let seed = ModelContext(container)
        let list = ShoppingList(name: "Weekly")
        let market = Store(name: "Market")
        let dairy = Category(name: "Dairy")
        let milk = Good(name: "Milk", category: dairy)
        seed.insert(list)
        seed.insert(market)
        seed.insert(dairy)
        seed.insert(milk)
        seed.insert(CategoryStoreOrder(order: 0, category: dairy))
        seed.insert(CategoryStoreOrder(order: 8, category: dairy, store: market))
        seed.insert(CategoryStoreOrder(order: 3, category: dairy, store: market))
        for shop in [nil, market] {
            let item = ShoppingListItem()
            seed.insert(item)
            item.good = milk
            item.list = list
            item.store = shop
        }
        try seed.save()

        let store = ShoppingDataStore(modelContainer: container)
        let weekly = try #require(try await store.getShoppingLists().first)
        let items = try await store.getShoppingListItems(list: weekly)
        let unassigned = try #require(items.first { $0.storeID == nil })
        let assigned = try #require(items.first { $0.storeID != nil })
        #expect(unassigned.categoryStoreOrder == nil)
        #expect(assigned.categoryStoreOrder == 3)
    }

    @Test("A stale good editor preserves a reassignment unless its edits conflict")
    func reassignedGood() async throws {
        let store = ShoppingDataStore(modelContainer: try makeInMemoryContainer())
        let milk = try await store.saveGood(item: nil, name: "Milk", category: "Dairy")
        _ = try await store.saveGood(item: milk, name: milk.name, category: "Fresh")

        await #expect(throws: ShoppingError.categoryChanged) {
            try await store.saveGood(item: milk, name: "Renamed", category: "Drinks")
        }
        #expect(try await store.getGoods(search: "").map(\.name) == ["Milk"])
        #expect(try await store.getCategories(search: "Drinks").isEmpty)

        let unchanged = try await store.saveGood(item: milk, name: "Whole milk", category: " dairy ")
        #expect(unchanged.category == "Fresh")
        let converged = try await store.saveGood(item: milk, name: milk.name, category: "FRESH")
        #expect(converged == unchanged)
    }

    @Test("A second coordinator clearing a category invalidates the first editor's membership")
    func externalMembershipChange() async throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "ShoppingManiac.sqlite")
        let first = ShoppingDataStore(modelContainer: try makeFileBackedContainer(url: url))
        let second = ShoppingDataStore(modelContainer: try makeFileBackedContainer(url: url))
        let dairy = try await first.saveCategory(item: nil, name: "Dairy", goods: [.init(name: "Milk")])
        let milk = try #require(try await first.getCategoryGoods(item: dairy).first)
        _ = try await second.saveCategory(item: dairy, name: dairy.name, goods: [], expectedGoodIDs: [milk.id])

        await #expect(throws: ShoppingError.membershipChanged) {
            try await first.saveCategory(
                item: dairy, name: "Fresh", goods: [CatalogSelection(milk)], expectedGoodIDs: [milk.id]
            )
        }
        #expect(try await first.getCategoryGoods(item: dairy).isEmpty)
        #expect(try await first.getCategories(search: "").map(\.name) == ["Dairy"])
    }
}
