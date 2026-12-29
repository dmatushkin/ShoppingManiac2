import Foundation
import SwiftData

extension ShoppingDataStore: ShoppingListArchiveRepository {
    /// Fetch the index and its contents without yielding to another edit on the store actor.
    func archiveSnapshot(for list: ShoppingListModel?) throws -> [ShoppingListImport] {
        beginOperation()
        let lists: [ShoppingList]
        if let list {
            lists = [try activeList(id: list.id)]
        } else {
            var descriptor = Self.activeLists
            descriptor.relationshipKeyPathsForPrefetching = [\.items]
            lists = try operationContext.fetch(descriptor)
        }

        var ids: [PersistentIdentifier: Int] = [:]
        func reference(_ record: some CatalogRecord) -> ArchiveCatalogReference {
            let key = record.persistentModelID
            let id = ids[key] ?? ids.count + 1
            ids[key] = id
            return ArchiveCatalogReference(id: id, isRemoved: record.isRemoved)
        }

        return try lists.map { list in
            let items = try (list.items ?? []).filter { !$0.isRemoved }.map { item in
                guard let good = item.good, !good.name.shoppingNormalizedName.isEmpty else {
                    let title = list.name.shoppingNormalizedName.nilIfEmpty
                        ?? list.date.formatted(date: .abbreviated, time: .omitted)
                    throw ShoppingListArchiveError.missingGood(list: title)
                }
                let store = item.store.flatMap { $0.name.shoppingNormalizedName.isEmpty ? nil : $0 }
                let details = ShoppingListItemDetails(
                    name: good.name, amount: item.quantity, store: store?.name ?? "",
                    isWeight: item.isWeight, price: item.price, isImportant: item.isImportant,
                    isPurchased: item.purchased, rating: item.rating
                )
                return ShoppingListImport.Item(
                    details: details, good: reference(good), store: store.map { reference($0) }
                )
            }
            return ShoppingListImport(name: list.name, date: list.date, items: items)
        }
    }

    func importShoppingLists(_ lists: [ShoppingListImport]) throws -> [ShoppingListModel] {
        let imported = try write {
            let items = lists.flatMap(\.items)
            let goods = try restoreCatalog(items.map { ($0.details.name, $0.good) }) {
                Good(name: $0, isRemoved: $1)
            }
            let stores = try restoreCatalog(items.map { ($0.details.store, $0.store) }) {
                Store(name: $0, isRemoved: $1)
            }
            return try lists.map { input in
                let list = insertList(name: input.name, date: input.date)
                for item in input.items {
                    try insertItem(
                        in: list, details: item.details,
                        good: goods.record(item.good, named: item.details.name),
                        store: stores.record(item.store, named: item.details.store)
                    )
                }
                return list
            }
        }
        return imported.map(Self.listSnapshot)
    }

    private struct RestoredCatalog<Record: CatalogRecord> {
        let legacy: [String: Record]
        var byID: [Int: Record] = [:]

        func record(_ reference: ArchiveCatalogReference?, named name: String) -> Record? {
            if let reference { return byID[reference.id] }
            return legacy[name.shoppingCanonicalName]
        }
    }

    /// Legacy files linked by name. New references are scoped to this import, across all lists.
    private func restoreCatalog<Record: CatalogRecord>(
        _ links: [(String, ArchiveCatalogReference?)],
        create: (String, Bool) -> Record
    ) throws -> RestoredCatalog<Record> {
        var legacyNames: [String] = []
        var entries: [Int: (name: String, isRemoved: Bool)] = [:]
        for (name, reference) in links {
            guard let reference else {
                legacyNames.append(name)
                continue
            }
            guard reference.id > 0, !name.shoppingNormalizedName.isEmpty else {
                throw ShoppingListArchiveError.invalidReference
            }
            let entry = (name, reference.isRemoved)
            if let prior = entries.updateValue(entry, forKey: reference.id), prior != entry {
                throw ShoppingListArchiveError.invalidReference
            }
        }

        let legacy = try resolve(names: legacyNames) { create($0, false) }
        var restored = RestoredCatalog(legacy: legacy)
        guard !entries.isEmpty else { return restored }
        let groups = Dictionary(grouping: entries) { $0.value.name.shoppingCanonicalName }
        let matches = try operationContext.fetch(FetchDescriptor<Record>(predicate: Record.matching(Array(groups.keys))))
        let existing = Dictionary(grouping: matches, by: \.canonicalName)
        for (key, group) in groups {
            let local = existing[key] ?? []
            let activeCount = group.count { !$0.value.isRemoved }
            for (id, entry) in group {
                if !entry.isRemoved, activeCount == 1, local.count == 1, let match = local.first,
                   match.name == entry.name {
                    restored.byID[id] = match
                } else {
                    // Keep a conflicting local catalog untouched. The imported item still retains
                    // its own historical spelling and can be shared again with the same links.
                    let record = create(entry.name, entry.isRemoved || !local.isEmpty)
                    operationContext.insert(record)
                    restored.byID[id] = record
                }
            }
        }
        return restored
    }
}
