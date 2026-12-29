import Foundation
import SwiftData
import Testing
@testable import ShoppingManiac

enum TestFailure: Error, Equatable, LocalizedError {
    case requested(String)

    var errorDescription: String? {
        switch self {
        case .requested(let message):
            message
        }
    }
}

@MainActor
final class StubRepository {
    var shoppingLists: [ShoppingListModel] = []
    var itemsByListID: [String: [ShoppingListItemModel]] = [:]
    var goods: [GoodsItemModel] = []
    var categories: [CategoriesItemModel] = []
    var stores: [StoresItemModel] = []
    var categoryGoods: [String: [GoodsItemModel]] = [:]
    var storeCategories: [String: [CategoriesItemModel]] = [:]

    var getShoppingListsError: Error?
    var addShoppingListError: Error?
    var removeShoppingListError: Error?
    var beforeReadingItems: (() async -> Void)?
    var getShoppingListItemsError: Error?
    var addShoppingListItemError: Error?
    var editShoppingListItemError: Error?
    var removeShoppingListItemError: Error?
    var togglePurchasedShoppingListItemError: Error?
    var saveGoodError: Error?
    var saveCategoryError: Error?
    var getCategoryGoodsError: Error?
    var getStoresError: Error?
    var saveStoreError: Error?
    var getStoreCategoriesError: Error?

    private(set) var addedShoppingListItems: [ShoppingListItemDetails] = []
    private(set) var editedShoppingListItems: [ShoppingListItemDetails] = []
    private(set) var removedShoppingListItems: [ShoppingListItemModel] = []
    private(set) var toggledShoppingListItems: [ShoppingListItemModel] = []
    private(set) var getShoppingListItemsCallCount = 0
    private(set) var getShoppingListsCallCount = 0
    private(set) var getGoodsCallCount = 0
    private(set) var getCategoriesCallCount = 0

    func getShoppingLists() async throws -> [ShoppingListModel] {
        getShoppingListsCallCount += 1
        if let getShoppingListsError { throw getShoppingListsError }
        return shoppingLists
    }

    func addShoppingList(name: String, date: Date) async throws -> ShoppingListModel {
        if let addShoppingListError { throw addShoppingListError }
        let list = ShoppingListModel(id: UUID().uuidString, name: name, date: date)
        shoppingLists.append(list)
        return list
    }

    func removeShoppingList(_ item: ShoppingListModel) async throws {
        if let removeShoppingListError { throw removeShoppingListError }
        shoppingLists.removeAll { $0.id == item.id }
        itemsByListID[item.id] = nil
    }

    func getShoppingListItems(list: ShoppingListModel) async throws -> [ShoppingListItemModel] {
        getShoppingListItemsCallCount += 1
        await beforeReadingItems?()
        if let getShoppingListItemsError { throw getShoppingListItemsError }
        return itemsByListID[list.id] ?? []
    }

    func addShoppingListItem(list: ShoppingListModel, details: ShoppingListItemDetails) async throws {
        if let addShoppingListItemError { throw addShoppingListItemError }
        addedShoppingListItems.append(details)
        itemsByListID[list.id, default: []].append(makeShoppingItem(
            title: details.name, store: details.store, isPurchased: details.isPurchased,
            amount: details.amount, isWeight: details.isWeight, price: details.price,
            isImportant: details.isImportant, rating: details.rating
        ))
    }

    func editShoppingListItem(item: ShoppingListItemModel, details: ShoppingListItemDetails) async throws {
        if let editShoppingListItemError { throw editShoppingListItemError }
        editedShoppingListItems.append(details)
    }

    func removeShoppingListItem(item: ShoppingListItemModel) async throws {
        if let removeShoppingListItemError { throw removeShoppingListItemError }
        removedShoppingListItems.append(item)
        for id in itemsByListID.keys {
            itemsByListID[id]?.removeAll { $0.id == item.id }
        }
    }

    func togglePurchasedShoppingListItem(item: ShoppingListItemModel) async throws {
        if let togglePurchasedShoppingListItemError { throw togglePurchasedShoppingListItemError }
        toggledShoppingListItems.append(item)
    }

    private func matches<Item: CatalogItem>(_ items: [Item], search: String, limit: Int?) -> [Item] {
        let result = search.isEmpty ? items : items.filter { $0.name.localizedCaseInsensitiveContains(search) }
        return limit.map { Array(result.prefix($0)) } ?? result
    }

    func getGoods(search: String, limit: Int?) async throws -> [GoodsItemModel] {
        getGoodsCallCount += 1
        return matches(goods, search: search, limit: limit)
    }

    func saveGood(item: GoodsItemModel?, name: String, category: String) async throws -> GoodsItemModel {
        if let saveGoodError { throw saveGoodError }
        let saved = GoodsItemModel(id: item?.id ?? UUID().uuidString, name: name, category: category)
        goods.removeAll { $0.id == saved.id }
        goods.append(saved)
        return saved
    }

    func removeGood(item: GoodsItemModel) async throws {
        goods.removeAll { $0.id == item.id }
    }

    func getCategories(search: String, limit: Int?) async throws -> [CategoriesItemModel] {
        getCategoriesCallCount += 1
        return matches(categories, search: search, limit: limit)
    }

    func saveCategory(
        item: CategoriesItemModel?, name: String, goods: [CatalogSelection], expectedGoodIDs: Set<String>?
    ) async throws -> CategoriesItemModel {
        if let saveCategoryError { throw saveCategoryError }
        let saved = CategoriesItemModel(id: item?.id ?? UUID().uuidString, name: name)
        categories.removeAll { $0.id == saved.id }
        categories.append(saved)
        categoryGoods[saved.id] = goods.map { GoodsItemModel(id: $0.id, name: $0.name, category: name) }
        return saved
    }

    func removeCategory(item: CategoriesItemModel) async throws {
        categories.removeAll { $0.id == item.id }
    }

    func getCategoryGoods(item: CategoriesItemModel) async throws -> [GoodsItemModel] {
        if let getCategoryGoodsError { throw getCategoryGoodsError }
        return categoryGoods[item.id] ?? []
    }

    func getStores(search: String, limit: Int?) async throws -> [StoresItemModel] {
        if let getStoresError { throw getStoresError }
        return matches(stores, search: search, limit: limit)
    }

    func saveStore(
        item: StoresItemModel?, name: String, categories: [CatalogSelection], expectedCategoryIDs: [String]?
    ) async throws -> StoresItemModel {
        if let saveStoreError { throw saveStoreError }
        let saved = StoresItemModel(id: item?.id ?? UUID().uuidString, name: name)
        stores.removeAll { $0.id == saved.id }
        stores.append(saved)
        storeCategories[saved.id] = categories.map { CategoriesItemModel(id: $0.id, name: $0.name) }
        return saved
    }

    func removeStore(item: StoresItemModel) async throws {
        stores.removeAll { $0.id == item.id }
    }

    func getStoreCategories(item: StoresItemModel) async throws -> [CategoriesItemModel] {
        if let getStoreCategoriesError { throw getStoreCategoriesError }
        return storeCategories[item.id] ?? []
    }
}

extension StubRepository: ShoppingListRepository, CatalogRepository {}

@MainActor
final class StubShoppingListExporter {
    var exportListError: Error?
    var exportBackupError: Error?
    private(set) var exportedLists: [ShoppingListModel] = []
    private(set) var exportedBackups = 0

    func exportList(listModel: ShoppingListModel) async throws -> ExportedList {
        if let exportListError { throw exportListError }
        exportedLists.append(listModel)
        return try ExportedList(data: Data("list".utf8), format: .list)
    }

    func exportBackup() async throws -> ExportedList {
        if let exportBackupError { throw exportBackupError }
        exportedBackups += 1
        return try ExportedList(data: Data("backup".utf8), format: .backup)
    }
}

extension StubShoppingListExporter: ShoppingListExporting {}

/// Allow delivery of the main-queue invalidations enqueued by a completed save.
@MainActor
func drainNotifications() async {
    await withCheckedContinuation { continuation in
        DispatchQueue.main.async { continuation.resume() }
    }
}

func makeInMemoryContainer() throws -> ModelContainer {
    try PersistenceController(inMemory: true).container
}

func makeFileBackedContainer(url: URL) throws -> ModelContainer {
    try PersistenceController(configuration: ModelConfiguration(url: url, cloudKitDatabase: .none)).container
}

func makeList(
    id: String = UUID().uuidString,
    name: String = "Groceries",
    date: Date = Date(timeIntervalSince1970: 1_000)
) -> ShoppingListModel {
    ShoppingListModel(id: id, name: name, date: date)
}

func makeShoppingItem(
    id: String = UUID().uuidString,
    title: String = "Milk",
    store: String = "",
    category: String = "",
    categoryStoreOrder: Int? = nil,
    isPurchased: Bool = false,
    amount: Decimal = 1,
    isWeight: Bool = false,
    price: Decimal = 0,
    isImportant: Bool = false,
    rating: Int = 0
) -> ShoppingListItemModel {
    ShoppingListItemModel(
        id: id,
        title: title,
        store: store,
        category: category,
        categoryStoreOrder: categoryStoreOrder,
        isPurchased: isPurchased,
        amount: amount,
        isWeight: isWeight,
        price: price,
        isImportant: isImportant,
        rating: rating
    )
}
