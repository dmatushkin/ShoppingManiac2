import Foundation
import SwiftData

extension ShoppingDataStore: CatalogRepository {
    func getGoods(search: String, limit: Int?) throws -> [GoodsItemModel] {
        try prepareCatalog()
        let key = search.shoppingCanonicalName
        let filter: Predicate<Good> = key.isEmpty
            ? #Predicate { !$0.isRemoved }
            : #Predicate { !$0.isRemoved && $0.canonicalName.contains(key) }
        var descriptor = FetchDescriptor(predicate: filter, sortBy: [SortDescriptor(\Good.name)])
        descriptor.fetchLimit = limit
        return try operationContext.fetch(descriptor).map(Self.goodSnapshot)
    }

    func saveGood(item: GoodsItemModel?, name: String, category: String) throws -> GoodsItemModel {
        let good = try write {
            let good = try saveRecord(item: item, name: name, invalidName: .unableToCreateGood, missing: .unableToGetGood) {
                Good(name: $0)
            }
            let category = category.shoppingNormalizedName
            let edited = category.shoppingCanonicalName
            let original = item?.category.shoppingCanonicalName ?? ""
            let current = Self.activeCategory(of: good)?.name.shoppingCanonicalName ?? ""
            // Preserve an untouched or already-applied link. Reject conflicting reassignments.
            guard edited != original, edited != current else { return good }
            guard current == original else { throw ShoppingError.categoryChanged }
            good.category = category.isEmpty ? nil : try resolve(name: category) { Category(name: $0) }
            return good
        }
        return Self.goodSnapshot(good)
    }

    func removeGood(item: GoodsItemModel) throws {
        try write {
            let good: Good = try record(id: item.id, or: .unableToGetGood)
            good.isRemoved = true
        }
    }

    func getCategories(search: String, limit: Int?) throws -> [CategoriesItemModel] {
        try prepareCatalog()
        let key = search.shoppingCanonicalName
        let filter: Predicate<Category> = key.isEmpty
            ? #Predicate { !$0.isRemoved && !$0.name.isEmpty }
            : #Predicate { !$0.isRemoved && !$0.name.isEmpty && $0.canonicalName.contains(key) }
        var descriptor = FetchDescriptor(predicate: filter, sortBy: [SortDescriptor(\Category.name)])
        descriptor.fetchLimit = limit
        return try operationContext.fetch(descriptor).map(Self.categorySnapshot)
    }

    func getCategoryGoods(item: CategoriesItemModel) throws -> [GoodsItemModel] {
        beginOperation()
        let category: Category = try record(id: item.id, or: .unableToGetCategory)
        return try activeGoods(in: category).map(Self.goodSnapshot)
    }

    func saveCategory(
        item: CategoriesItemModel?, name: String, goods: [CatalogSelection], expectedGoodIDs: Set<String>? = nil
    ) throws -> CategoriesItemModel {
        let category = try write {
            let category = try saveRecord(item: item, name: name, invalidName: .unableToCreateCategory, missing: .unableToGetCategory) {
                Category(name: $0)
            }
            let current = item == nil ? [] : try activeGoods(in: category)
            if let expectedGoodIDs, Set(current.map(Self.persistentIDString)) != expectedGoodIDs {
                throw ShoppingError.membershipChanged
            }
            let selected = try members(goods, missing: .unableToGetGood) { Good(name: $0) }
            let ids = Set(selected.map(\.persistentModelID))
            for good in current where !ids.contains(good.persistentModelID) {
                good.category = nil
            }
            for good in selected {
                good.category = category
            }
            return category
        }
        return Self.categorySnapshot(category)
    }

    func removeCategory(item: CategoriesItemModel) throws {
        try write {
            let category: Category = try record(id: item.id, or: .unableToGetCategory)
            category.isRemoved = true
        }
    }

    func getStores(search: String, limit: Int?) throws -> [StoresItemModel] {
        try prepareCatalog()
        let key = search.shoppingCanonicalName
        let filter: Predicate<Store> = key.isEmpty
            ? #Predicate { !$0.isRemoved && !$0.name.isEmpty }
            : #Predicate { !$0.isRemoved && !$0.name.isEmpty && $0.canonicalName.contains(key) }
        var descriptor = FetchDescriptor(predicate: filter, sortBy: [SortDescriptor(\Store.name)])
        descriptor.fetchLimit = limit
        return try operationContext.fetch(descriptor).map(Self.storeSnapshot)
    }

    func getStoreCategories(item: StoresItemModel) throws -> [CategoriesItemModel] {
        beginOperation()
        let store: Store = try record(id: item.id, or: .unableToGetStore)
        let orders = try sortedOrders(in: store)
        return Self.visibleCategories(in: orders).map(Self.categorySnapshot)
    }

    private func sortedOrders(in store: Store) throws -> [CategoryStoreOrder] {
        let id = store.persistentModelID
        let descriptor = FetchDescriptor<CategoryStoreOrder>(predicate: #Predicate { $0.store?.persistentModelID == id })
        return try operationContext.fetch(descriptor).sorted { lhs, rhs in
            if lhs.order != rhs.order { return lhs.order < rhs.order }
            return lhs.persistentModelID < rhs.persistentModelID
        }
    }

    /// Multiple devices can add the same category. Its first position wins.
    private static func visibleCategories(in orders: [CategoryStoreOrder]) -> [Category] {
        var seen = Set<PersistentIdentifier>()
        return orders.compactMap { order in
            guard let category = order.category, !category.isRemoved,
                  seen.insert(category.persistentModelID).inserted else { return nil }
            return category
        }
    }

    func saveStore(
        item: StoresItemModel?, name: String, categories: [CatalogSelection], expectedCategoryIDs: [String]? = nil
    ) throws -> StoresItemModel {
        let store = try write {
            let store = try saveRecord(item: item, name: name, invalidName: .unableToCreateStore, missing: .unableToGetStore) {
                Store(name: $0)
            }
            let orders = item == nil ? [] : try sortedOrders(in: store)
            let current = Self.visibleCategories(in: orders)
            if let expectedCategoryIDs, current.map(Self.persistentIDString) != expectedCategoryIDs {
                throw ShoppingError.membershipChanged
            }
            let selected = try members(categories, missing: .unableToGetCategory) { Category(name: $0) }
            // A rename must also preserve noncontiguous positions from older stores.
            if current.map(\.persistentModelID) == selected.map(\.persistentModelID) {
                return store
            }
            var existing = [PersistentIdentifier: CategoryStoreOrder]()
            // A synced link can arrive before its category. Keep its position, as for retired categories.
            var reserved = Set<Int>()
            for order in orders {
                guard let category = order.category, !category.isRemoved else {
                    reserved.insert(order.order)
                    continue
                }
                let id = category.persistentModelID
                guard existing[id] == nil else {
                    operationContext.delete(order)
                    continue
                }
                existing[id] = order
            }
            var index = 0
            for category in selected {
                while reserved.contains(index) { index += 1 }
                if let order = existing.removeValue(forKey: category.persistentModelID) {
                    order.order = index
                } else {
                    operationContext.insert(CategoryStoreOrder(order: index, category: category, store: store))
                }
                index += 1
            }
            for order in existing.values {
                operationContext.delete(order)
            }
            return store
        }
        return Self.storeSnapshot(store)
    }

    func removeStore(item: StoresItemModel) throws {
        try write {
            let store: Store = try record(id: item.id, or: .unableToGetStore)
            store.isRemoved = true
        }
    }

    private func activeGoods(in category: Category) throws -> [Good] {
        let id = category.persistentModelID
        let descriptor = FetchDescriptor<Good>(
            predicate: #Predicate { !$0.isRemoved && $0.category?.persistentModelID == id },
            sortBy: [SortDescriptor(\.name)]
        )
        return try operationContext.fetch(descriptor)
    }

    /// The catalog hides removed categories while existing shopping items retain their history.
    private static func activeCategory(of good: Good) -> Category? {
        guard let category = good.category, !category.isRemoved else { return nil }
        return category
    }

    private static func goodSnapshot(_ good: Good) -> GoodsItemModel {
        GoodsItemModel(id: persistentIDString(good), name: good.name, category: activeCategory(of: good)?.name ?? "")
    }

    private static func categorySnapshot(_ category: Category) -> CategoriesItemModel {
        CategoriesItemModel(id: persistentIDString(category), name: category.name)
    }

    private static func storeSnapshot(_ store: Store) -> StoresItemModel {
        StoresItemModel(id: persistentIDString(store), name: store.name)
    }
}
