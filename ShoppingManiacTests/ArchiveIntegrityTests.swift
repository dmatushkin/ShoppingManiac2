import Foundation
import SwiftData
import Testing
@testable import ShoppingManiac

@MainActor
struct ArchiveIntegrityTests {
    /// Simulate migrated data, including links that the current editor would not create.
    private func source(_ rows: [(String, Good?, Store?)]) throws -> ShoppingDataStore {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        for (name, good, store) in rows {
            let list = ShoppingList(name: name)
            let item = ShoppingListItem()
            context.insert(list)
            context.insert(item)
            item.list = list
            item.good = good
            item.store = store
        }
        try context.save()
        return ShoppingDataStore(modelContainer: container)
    }

    @Test("An unnamed item prevents sharing and backup and identifies the list to repair", arguments: [nil, " \n "])
    func unnamedItem(name: String?) async throws {
        let repository = try source([
            ("Weekly", Good(name: "Bread"), nil),
            ("Weekend", name.map { Good(name: $0) }, nil)
        ])
        let serializer = ShoppingListSerializer(repository: repository)
        let lists = try await repository.getShoppingLists()
        let list = try #require(lists.first { $0.name == "Weekend" })
        let failure = ShoppingListArchiveError.missingGood(list: "Weekend")
        await #expect(throws: failure) {
            try await serializer.exportList(listModel: list)
        }
        await #expect(throws: failure) {
            try await serializer.exportBackup()
        }

        let items = try await repository.getShoppingListItems(list: list)
        let invalid = try #require(items.first)
        try await repository.removeShoppingListItem(item: invalid)
        _ = try await serializer.exportBackup()
        try await repository.removeShoppingList(list)
        let remaining = try await repository.archiveSnapshot(for: nil)
        #expect(remaining.map(\.name) == ["Weekly"])
        await #expect(throws: ShoppingError.unableToGetShoppingList) {
            try await serializer.exportList(listModel: list)
        }
    }

    @Test("Backup preserves the pairing of live and removed goods and stores across lists")
    func historicalLinks() async throws {
        let removedGood = Good(name: "Café", isRemoved: true)
        let removedStore = Store(name: "Marché", isRemoved: true)
        let liveGood = Good(name: "Cafe")
        let liveStore = Store(name: "Marche")
        let repository = try source([
            ("Past", removedGood, removedStore),
            ("Current", liveGood, liveStore),
            ("Elsewhere", liveGood, removedStore),
            ("Again", removedGood, liveStore)
        ])
        let data = try await ShoppingListSerializer(repository: repository).exportBackup()
        let destination = ShoppingDataStore(modelContainer: try makeInMemoryContainer())
        let lists = try await ShoppingListSerializer(repository: destination).importBackup(data: data)
        func row(_ name: String) async throws -> ShoppingListItemModel {
            let list = try #require(lists.first { $0.name == name })
            let items = try await destination.getShoppingListItems(list: list)
            return try #require(items.first)
        }

        let past = try await row("Past")
        let current = try await row("Current")
        let elsewhere = try await row("Elsewhere")
        let again = try await row("Again")
        #expect(past.title == "Café")
        #expect(past.store == "Marché")
        #expect(current.title == "Cafe")
        #expect(current.store == "Marche")
        #expect(past.goodID != current.goodID)
        #expect(past.storeID != current.storeID)
        #expect(elsewhere.goodID == current.goodID)
        #expect(elsewhere.storeID == past.storeID)
        #expect(again.goodID == past.goodID)
        #expect(again.storeID == current.storeID)

        let goods = try await destination.getGoods(search: "")
        let stores = try await destination.getStores(search: "")
        let currentGoodID = try #require(current.goodID)
        let currentStoreID = try #require(current.storeID)
        try #require(goods.map(\.id) == [currentGoodID])
        try #require(stores.map(\.id) == [currentStoreID])
        _ = try await destination.saveGood(item: goods[0], name: "Coffee", category: "")
        _ = try await destination.saveStore(item: stores[0], name: "Market", categories: [])

        let historical = try await row("Past")
        let renamed = try await row("Current")
        let newGood = try await row("Elsewhere")
        let newStore = try await row("Again")
        #expect(historical.title == "Café")
        #expect(historical.store == "Marché")
        #expect(renamed.title == "Coffee")
        #expect(renamed.store == "Market")
        #expect(newGood.title == "Coffee")
        #expect(newGood.store == "Marché")
        #expect(newStore.title == "Café")
        #expect(newStore.store == "Market")
    }

    @Test("Identically named active records remain distinct in a fresh store")
    func duplicateActiveNames() async throws {
        let repository = try source([
            ("First", Good(name: "Tea"), Store(name: "Market")),
            ("Second", Good(name: "Tea"), Store(name: "Market"))
        ])
        let data = try await ShoppingListSerializer(repository: repository).exportBackup()
        let destination = ShoppingDataStore(modelContainer: try makeInMemoryContainer())
        let lists = try await ShoppingListSerializer(repository: destination).importBackup(data: data)
        try #require(lists.count == 2)
        let first = try await destination.getShoppingListItems(list: lists[0])
        let second = try await destination.getShoppingListItems(list: lists[1])
        #expect(first.first?.goodID != second.first?.goodID)
        #expect(first.first?.storeID != second.first?.storeID)
        #expect(try await destination.getGoods(search: "").count == 2)
        #expect(try await destination.getStores(search: "").count == 2)
    }

    @Test("A shared list preserves spellings without renaming or merging with a conflicting local catalog")
    func localConflicts() async throws {
        let repository = try source([("Visitors", Good(name: "Café"), Store(name: "Market"))])
        let lists = try await repository.getShoppingLists()
        let list = try #require(lists.first)
        let data = try await ShoppingListSerializer(repository: repository).exportList(listModel: list)
        let destination = try source([
            ("Local", Good(name: "Cafe"), Store(name: "Market")),
            ("Other", nil, Store(name: "Market"))
        ])
        let goods = try await destination.getGoods(search: "")
        let stores = try await destination.getStores(search: "")
        let imported = try await ShoppingListSerializer(repository: destination).importList(data: data)
        let items = try await destination.getShoppingListItems(list: imported)
        let item = try #require(items.first)
        #expect(item.title == "Café")
        #expect(item.store == "Market")
        #expect(!goods.contains { $0.id == item.goodID })
        #expect(!stores.contains { $0.id == item.storeID })
        let remainingGoods = try await destination.getGoods(search: "")
        let remainingStores = try await destination.getStores(search: "")
        #expect(remainingGoods == goods)
        #expect(Set(remainingStores) == Set(stores))
    }

    @Test("Contradictory references reject the whole backup without leaking newly inserted goods")
    func conflictingReferences() async throws {
        let repository = ShoppingDataStore(modelContainer: try makeInMemoryContainer())
        let data = Data("""
        {"version":4,"lists":[
          {"version":4,"name":"First","date":"1970-01-01T00:00:00Z","items":[
            {"good":"Milk","store":"Market","price":3,"quantity":1,"rating":0,"purchased":true,
             "isWeight":false,"isImportant":false,"goodReference":{"id":1,"isRemoved":false},
             "storeReference":{"id":2,"isRemoved":false}}
          ]},
          {"version":4,"name":"Second","date":"1970-01-01T00:00:00Z","items":[
            {"good":"Milk","store":"Other","price":3,"quantity":1,"rating":0,"purchased":true,
             "isWeight":false,"isImportant":false,"goodReference":{"id":1,"isRemoved":false},
             "storeReference":{"id":2,"isRemoved":false}}
          ]}
        ]}
        """.utf8)

        await #expect(throws: ShoppingListArchiveError.invalidReference) {
            try await ShoppingListSerializer(repository: repository).importBackup(data: data)
        }
        #expect(try await repository.getShoppingLists().isEmpty)
        #expect(try await repository.getGoods(search: "").isEmpty)
        #expect(try await repository.getStores(search: "").isEmpty)
    }
}
