import Foundation
import SwiftData

extension ShoppingDataStore: ShoppingListRepository {
    static var activeLists: FetchDescriptor<ShoppingList> {
        FetchDescriptor(
            predicate: #Predicate { !$0.isRemoved },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
    }

    func getShoppingLists() throws -> [ShoppingListModel] {
        beginOperation()
        return try operationContext.fetch(Self.activeLists).map(Self.listSnapshot)
    }

    func addShoppingList(name: String, date: Date) throws -> ShoppingListModel {
        let list = try write { insertList(name: name, date: date) }
        return Self.listSnapshot(list)
    }

    func removeShoppingList(_ item: ShoppingListModel) throws {
        try write {
            let list = try activeList(id: item.id)
            list.isRemoved = true
        }
    }

    func getShoppingListItems(list: ShoppingListModel) throws -> [ShoppingListItemModel] {
        beginOperation()
        let listID = try activeList(id: list.id).persistentModelID
        let descriptor = FetchDescriptor<ShoppingListItem>(
            predicate: #Predicate { !$0.isRemoved && $0.list?.persistentModelID == listID }
        )
        return try operationContext.fetch(descriptor).map(Self.itemSnapshot)
    }

    func addShoppingListItem(list: ShoppingListModel, details: ShoppingListItemDetails) throws {
        try write {
            let parent = try activeList(id: list.id)
            try insertItem(in: parent, details: details)
        }
    }

    func editShoppingListItem(item: ShoppingListItemModel, details: ShoppingListItemDetails) throws {
        try write {
            let existing = try activeItem(id: item.id)
            try apply(details, to: existing, original: item)
        }
    }

    func removeShoppingListItem(item: ShoppingListItemModel) throws {
        try write {
            let existing = try activeItem(id: item.id)
            existing.isRemoved = true
        }
    }

    func togglePurchasedShoppingListItem(item: ShoppingListItemModel) throws {
        try write {
            let existing = try activeItem(id: item.id)
            // Another device may already have made the change shown by this tap.
            existing.purchased = !item.isPurchased
        }
    }

    /// Rejects snapshots retained after the list was removed.
    func activeList(id: String) throws -> ShoppingList {
        let list: ShoppingList = try record(id: id, or: .unableToGetShoppingList)
        guard !list.isRemoved else { throw ShoppingError.unableToGetShoppingList }
        return list
    }

    /// Returns an item only while both the item and its parent list are available.
    private func activeItem(id: String) throws -> ShoppingListItem {
        let item: ShoppingListItem = try record(id: id, or: .unableToGetShoppingItem)
        guard !item.isRemoved, item.list?.isRemoved == false else { throw ShoppingError.unableToGetShoppingItem }
        return item
    }

    func insertList(name: String, date: Date) -> ShoppingList {
        let list = ShoppingList(name: name.shoppingNormalizedName, date: date)
        operationContext.insert(list)
        return list
    }

    func insertItem(
        in list: ShoppingList,
        details: ShoppingListItemDetails,
        good: Good? = nil,
        store: Store? = nil
    ) throws {
        let item = ShoppingListItem()
        operationContext.insert(item)
        item.list = list
        item.purchased = details.isPurchased
        try apply(details, to: item, good: good, store: store)
    }

    private func apply(
        _ details: ShoppingListItemDetails,
        to item: ShoppingListItem,
        original: ShoppingListItemModel? = nil,
        good: Good? = nil,
        store: Store? = nil
    ) throws {
        let name = details.name.shoppingNormalizedName
        guard !name.isEmpty else { throw ShoppingError.invalidShoppingItemName }
        // Unchanged links follow catalog renames and preserve retired records.
        if details.changesGood(from: original) {
            let selected: Good
            if let id = details.goodID {
                selected = try activeRecord(id: id, or: .unableToGetGood)
            } else {
                selected = try good ?? resolve(name: name) { Good(name: $0) }
            }
            if let original {
                try checkLink(original: original.goodID, current: item.good, selected: selected)
            }
            item.good = selected
        }
        if details.changesStore(from: original) {
            let selected: Store?
            let label = details.store.shoppingNormalizedName
            if let id = details.storeID {
                selected = try activeRecord(id: id, or: .unableToGetStore)
            } else {
                selected = label.isEmpty ? nil : try store ?? resolve(name: label) { Store(name: $0) }
            }
            if let original {
                try checkLink(original: original.storeID, current: item.store, selected: selected)
            }
            item.store = selected
        }
        item.quantity = try merged(original?.amount, item.quantity, details.amount)
        item.rating = try merged(original?.rating, item.rating, details.rating)
        item.isWeight = try merged(original?.isWeight, item.isWeight, details.isWeight)
        item.price = try merged(original?.price, item.price, details.price)
        item.isImportant = try merged(original?.isImportant, item.isImportant, details.isImportant)
    }

    private func checkLink<T: CatalogRecord>(original: String?, current: T?, selected: T?) throws {
        if current?.persistentModelID != selected?.persistentModelID,
           current.map(Self.persistentIDString) != original {
            throw ShoppingError.itemChanged
        }
    }

    /// Apply only deliberate edits. Two writers may independently reach the same value.
    private func merged<Value: Equatable>(_ original: Value?, _ current: Value, _ edited: Value) throws -> Value {
        guard let original else { return edited }
        if original == edited { return current }
        guard current == original || current == edited else { throw ShoppingError.itemChanged }
        return edited
    }

    static func listSnapshot(_ list: ShoppingList) -> ShoppingListModel {
        ShoppingListModel(id: persistentIDString(list), name: list.name, date: list.date)
    }

    private static func itemSnapshot(_ item: ShoppingListItem) -> ShoppingListItemModel {
        let category = item.good?.category
        let order = item.store.flatMap { store in
            category?.orders?.filter { $0.store?.persistentModelID == store.persistentModelID }.map(\.order).min()
        }
        return ShoppingListItemModel(
            id: persistentIDString(item),
            title: item.good?.name ?? "",
            store: item.store?.name ?? "",
            category: category?.name ?? "",
            categoryStoreOrder: order,
            isPurchased: item.purchased,
            amount: item.quantity,
            isWeight: item.isWeight,
            price: item.price,
            isImportant: item.isImportant,
            rating: item.rating,
            goodID: item.good.map(Self.persistentIDString),
            storeID: item.store.map(Self.persistentIDString)
        )
    }
}
