import Foundation
import SwiftData
import Testing
@testable import ShoppingManiac

@MainActor
private final class ArchiveSpy {
    var readError: Error?
    var importError: Error?
    var importedLists: [ShoppingListModel]?
    var read: (() async throws -> [ShoppingListImport])?
    private(set) var requests: [ShoppingListModel?] = []
    private(set) var importShoppingListsCallCount = 0

    func archiveSnapshot(for list: ShoppingListModel?) async throws -> [ShoppingListImport] {
        requests.append(list)
        if let readError { throw readError }
        return try await read?() ?? []
    }

    func importShoppingLists(_ lists: [ShoppingListImport]) async throws -> [ShoppingListModel] {
        importShoppingListsCallCount += 1
        if let importError { throw importError }
        return importedLists ?? lists.map { makeList(name: $0.name, date: $0.date) }
    }
}

extension ArchiveSpy: ShoppingListArchiveRepository {}

@MainActor
struct ShoppingListSerializerTests {
    @Test("Export uses numeric JSON fields and only file-local IDs")
    func exportList() async throws {
        let repository = ShoppingDataStore(modelContainer: try makeInMemoryContainer())
        let list = try await repository.addShoppingList(name: "Weekend", date: Date())
        try await repository.addShoppingListItem(list: list, details: ShoppingListItemDetails(
            name: "Milk", amount: 0.125, store: "Market", isWeight: true, price: 1234.0625,
            isImportant: false, isPurchased: false, rating: 4
        ))

        let serializer = ShoppingListSerializer(repository: repository)
        let data = try await serializer.exportList(listModel: list)
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let items = try #require(json["items"] as? [[String: Any]])
        let item = try #require(items.first)

        #expect(json["version"] as? Int == 4)
        #expect(json["name"] as? String == "Weekend")
        #expect(item["good"] as? String == "Milk")
        #expect(item["quantity"] as? Double == 0.125)
        #expect(item["price"] as? Double == 1234.0625)
        #expect(item["rating"] as? Int == 4)
        let good = try #require(item["goodReference"] as? [String: Any])
        let store = try #require(item["storeReference"] as? [String: Any])
        #expect(good["id"] is Int)
        #expect(store["id"] is Int)
        let saved = try await repository.getShoppingListItems(list: list)
        let row = try #require(saved.first)
        let ids = [list.id, row.id, try #require(row.goodID), try #require(row.storeID)]
        let contents = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\\/", with: "/")
        #expect(ids.allSatisfy { !contents.contains($0) })
    }

    @Test("Single-list sharing preserves all item fields")
    func listRoundTrip() async throws {
        let repository = ShoppingDataStore(modelContainer: try makeInMemoryContainer())
        let serializer = ShoppingListSerializer(repository: repository)
        let list = try await repository.addShoppingList(name: "Weekend", date: Date(timeIntervalSince1970: 1_000))
        let details = ShoppingListItemDetails(
            name: "Milk", amount: 0.125, store: "Market", isWeight: true, price: 3.0625,
            isImportant: true, isPurchased: true, rating: 5
        )
        try await repository.addShoppingListItem(list: list, details: details)

        let data = try await serializer.exportList(listModel: list)
        let imported = try await serializer.importList(data: data)
        let originalItems = try await repository.getShoppingListItems(list: list)
        let original = try #require(originalItems.first)
        let items = try await repository.getShoppingListItems(list: imported)
        let item = try #require(items.first)

        #expect(imported.id != list.id)
        #expect(imported.name == list.name)
        #expect(imported.date == list.date)
        #expect(items.count == 1)
        #expect(item.title == details.name)
        #expect(item.store == details.store)
        #expect(item.goodID == original.goodID)
        #expect(item.storeID == original.storeID)
        #expect(item.amount == details.amount)
        #expect(item.isWeight == details.isWeight)
        #expect(item.price == details.price)
        #expect(item.isImportant == details.isImportant)
        #expect(item.isPurchased == details.isPurchased)
        #expect(item.rating == details.rating)
    }

    @Test("Restoring a backup in a fresh store keeps each list's items, decimals and ratings")
    func backupRoundTrip() async throws {
        let source = ShoppingDataStore(modelContainer: try makeInMemoryContainer())
        let first = try await source.addShoppingList(name: "First", date: Date(timeIntervalSince1970: 1))
        let second = try await source.addShoppingList(name: "Second", date: Date(timeIntervalSince1970: 2))
        let fractionalPrice = try #require(Decimal(string: "12.345"))
        let largePrice = try #require(Decimal(string: "1234.56"))
        try await source.addShoppingListItem(list: first, details: ShoppingListItemDetails(
            name: "Apple", amount: 0.125, store: "Market", isWeight: true, price: fractionalPrice,
            isImportant: false, isPurchased: false, rating: 4
        ))
        try await source.addShoppingListItem(list: second, details: ShoppingListItemDetails(
            name: "Eggs", amount: 1250, store: "", isWeight: false, price: largePrice,
            isImportant: true, isPurchased: true, rating: 1
        ))

        let data = try await ShoppingListSerializer(repository: source).exportBackup()
        let destination = ShoppingDataStore(modelContainer: try makeInMemoryContainer())
        let restored = try await ShoppingListSerializer(repository: destination).importBackup(data: data)
        try #require(restored.map(\.name) == ["Second", "First"])
        let fruit = try await destination.getShoppingListItems(list: restored[1])
        let eggs = try await destination.getShoppingListItems(list: restored[0])

        #expect(fruit.map(\.title) == ["Apple"])
        #expect(fruit.first?.amount == 0.125)
        #expect(fruit.first?.price == fractionalPrice)
        #expect(fruit.first?.rating == 4)
        #expect(eggs.map(\.title) == ["Eggs"])
        #expect(eggs.first?.amount == 1250)
        #expect(eggs.first?.price == largePrice)
        #expect(eggs.first?.rating == 1)
    }

    @Test("Version 3 files without ratings restore with a zero rating")
    func legacyBackup() async throws {
        let repository = ShoppingDataStore(modelContainer: try makeInMemoryContainer())
        let data = Data("""
        {"version":3,"lists":[
          {"version":3,"name":"First","date":"1970-01-01T00:00:00Z","items":[
            {"good":"Milk","store":"","price":3.125,"quantity":1,"purchased":true,"isWeight":false,"isImportant":false}
          ]}
        ]}
        """.utf8)
        let restored = try await ShoppingListSerializer(repository: repository).importBackup(data: data)
        let list = try #require(restored.first)
        let items = try await repository.getShoppingListItems(list: list)

        #expect(items.first?.rating == 0)
        #expect(items.first?.price == 3.125)
        #expect(items.first?.isPurchased == true)
    }

    @Test("Malformed list JSON fails to decode")
    func importMalformedListThrows() async {
        let serializer = ShoppingListSerializer(repository: ArchiveSpy())
        let data = Data(#"{"name":"Weekend","date":42,"items":[]}"#.utf8)
        await #expect(throws: DecodingError.self) {
            try await serializer.importList(data: data)
        }
    }

    @Test("Malformed backup JSON fails to decode")
    func importMalformedBackupThrows() async {
        let serializer = ShoppingListSerializer(repository: ArchiveSpy())
        let data = Data(#"{"lists":42}"#.utf8)
        await #expect(throws: DecodingError.self) {
            try await serializer.importBackup(data: data)
        }
    }

    @Test("Invalid dates fail instead of using the current date")
    func importInvalidDateThrows() async {
        let serializer = ShoppingListSerializer(repository: ArchiveSpy())
        let data = Data(#"{"version":3,"name":"Weekend","date":"not-a-date","items":[]}"#.utf8)
        let failure = ShoppingListSerializer.ImportError.invalidDate("not-a-date")
        await #expect(throws: failure) {
            try await serializer.importList(data: data)
        }
        #expect(failure.localizedDescription.contains("not-a-date"))
    }

    @Test("An unversioned list restores the original localized date and time")
    func localizedListDate() async throws {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let timestamp = DateFormatter.localizedString(from: date, dateStyle: .medium, timeStyle: .medium)
        let legacyList: [String: Any] = ["name": "Weekend", "date": timestamp, "items": []]
        let data = try JSONSerialization.data(withJSONObject: legacyList)
        let serializer = ShoppingListSerializer(repository: ArchiveSpy())
        let list = try await serializer.importList(data: data)
        #expect(list.date == date)
    }

    @Test("Exporting a list missing from the snapshot fails without sharing an empty list")
    func missingExportSnapshot() async {
        let repository = ArchiveSpy()
        let serializer = ShoppingListSerializer(repository: repository)
        let list = makeList()
        await #expect(throws: ShoppingError.unableToGetShoppingList) {
            try await serializer.exportList(listModel: list)
        }
        #expect(repository.requests == [list])
    }

    @Test("An import without a newly assigned list identity reports a failure")
    func missingImportResult() async {
        let repository = ArchiveSpy()
        repository.importedLists = []
        let serializer = ShoppingListSerializer(repository: repository)
        let data = Data(#"{"name":"Weekend","date":"1970-01-01T00:00:00Z","items":[]}"#.utf8)
        let failure = ShoppingListSerializer.ImportError.missingImportedList
        await #expect(throws: failure) {
            try await serializer.importList(data: data)
        }
        #expect(failure.localizedDescription.contains("not imported"))
        #expect(repository.importShoppingListsCallCount == 1)
    }

    @Test("An unknown backup version is reported before writing any list")
    func unsupportedBackupVersion() async {
        let repository = ArchiveSpy()
        let serializer = ShoppingListSerializer(repository: repository)
        let data = Data(#"{"version":99,"lists":[]}"#.utf8)
        let failure = ShoppingListSerializer.ImportError.unsupportedBackupVersion(99)
        await #expect(throws: failure) {
            try await serializer.importBackup(data: data)
        }
        #expect(failure.localizedDescription.contains("99"))
        #expect(repository.importShoppingListsCallCount == 0)
    }

    @Test("A nonpositive catalog link rolls back the list and its new good", arguments: [0, -1])
    func invalidStoreReference(id: Int) async throws {
        let repository = ShoppingDataStore(modelContainer: try makeInMemoryContainer())
        let serializer = ShoppingListSerializer(repository: repository)
        let data = Data("""
        {"version":4,"name":"Weekend","date":"1970-01-01T00:00:00Z","items":[
          {"good":"Milk","store":"Market","price":3,"quantity":1,"rating":0,"purchased":false,
           "isWeight":false,"isImportant":false,"goodReference":{"id":1,"isRemoved":false},
           "storeReference":{"id":\(id),"isRemoved":false}}
        ]}
        """.utf8)
        let failure = ShoppingListArchiveError.invalidReference
        await #expect(throws: failure) {
            try await serializer.importList(data: data)
        }
        #expect(failure.localizedDescription.contains("references"))
        #expect(try await repository.getShoppingLists().isEmpty)
        #expect(try await repository.getGoods(search: "").isEmpty)
        #expect(try await repository.getStores(search: "").isEmpty)
    }

    @Test("Export propagates repository failures")
    func exportListPropagatesFailure() async {
        let repository = ArchiveSpy()
        repository.readError = TestFailure.requested("items failed")
        let serializer = ShoppingListSerializer(repository: repository)

        await #expect(throws: TestFailure.requested("items failed")) {
            try await serializer.exportList(listModel: makeList())
        }
    }

    @Test("Backup requests the entire snapshot once and reports when there are no lists")
    func emptyBackup() async {
        let repository = ArchiveSpy()
        let serializer = ShoppingListSerializer(repository: repository)
        await #expect(throws: ShoppingListArchiveError.emptyBackup) {
            try await serializer.exportBackup()
        }
        #expect(repository.requests == [nil])
    }

    @Test("A catalog rename after the snapshot cannot split a shared good across lists")
    func singleSnapshot() async throws {
        let source = ShoppingDataStore(modelContainer: try makeInMemoryContainer())
        for name in ["First", "Second"] {
            let list = try await source.addShoppingList(name: name, date: Date())
            try await source.addShoppingListItem(list: list, details: ShoppingListItemDetails(
                name: "Milk", amount: 1, store: "", isWeight: false, price: 2,
                isImportant: false, isPurchased: false, rating: 0
            ))
        }
        let spy = ArchiveSpy()
        spy.read = {
            let snapshot = try await source.archiveSnapshot(for: nil)
            let milk = try #require(try await source.getGoods(search: "Milk").first)
            _ = try await source.saveGood(item: milk, name: "Whole Milk", category: "")
            return snapshot
        }
        let data = try await ShoppingListSerializer(repository: spy).exportBackup()
        #expect(spy.requests == [nil])

        let destination = ShoppingDataStore(modelContainer: try makeInMemoryContainer())
        let lists = try await ShoppingListSerializer(repository: destination).importBackup(data: data)
        try #require(lists.count == 2)
        let goods = try await destination.getGoods(search: "")
        #expect(goods.map(\.name) == ["Milk"])
        for list in lists {
            let row = try #require(try await destination.getShoppingListItems(list: list).first)
            #expect(row.goodID == goods.first?.id)
        }
    }

    @Test("Single-list import propagates transactional failures")
    func importListPropagatesFailure() async {
        let repository = ArchiveSpy()
        repository.importError = TestFailure.requested("import failed")
        let serializer = ShoppingListSerializer(repository: repository)
        let data = Data(#"{"name":"Weekend","date":"1970-01-01T00:00:00Z","items":[]}"#.utf8)

        await #expect(throws: TestFailure.requested("import failed")) {
            try await serializer.importList(data: data)
        }
    }

    @Test("Backup import uses one transactional call")
    func importBackupUsesBatchImport() async throws {
        let repository = ArchiveSpy()
        let serializer = ShoppingListSerializer(repository: repository)
        let backup = Data("""
        {"version":3,"lists":[
          {"version":3,"name":"First","date":"1970-01-01T00:00:00.000Z","items":[]},
          {"version":3,"name":"Second","date":"1970-01-01T00:00:00.000Z","items":[]}
        ]}
        """.utf8)

        let imported = try await serializer.importBackup(data: backup)

        #expect(repository.importShoppingListsCallCount == 1)
        #expect(imported.map(\.name) == ["First", "Second"])
    }

    @Test("An invalid later list prevents any backup write")
    func importValidatesEntireBackupBeforeWriting() async {
        let repository = ArchiveSpy()
        let serializer = ShoppingListSerializer(repository: repository)
        let backup = Data("""
        {"version":3,"lists":[
          {"version":3,"name":"First","date":"1970-01-01T00:00:00.000Z","items":[]},
          {"version":99,"name":"Second","date":"1970-01-01T00:00:00.000Z","items":[]}
        ]}
        """.utf8)

        let failure = ShoppingListSerializer.ImportError.unsupportedListVersion(99)
        await #expect(throws: failure) {
            try await serializer.importBackup(data: backup)
        }
        #expect(failure.localizedDescription.contains("99"))
        #expect(repository.importShoppingListsCallCount == 0)
    }

    @Test("Current backups never silently fall back to resolving names", arguments: [3, 4])
    func missingReferences(listVersion: Int) async {
        let repository = ArchiveSpy()
        let serializer = ShoppingListSerializer(repository: repository)
        let data = Data("""
        {"version":4,"lists":[
          {"version":\(listVersion),"name":"First","date":"1970-01-01T00:00:00Z","items":[
            {"good":"Milk","store":"","price":3,"quantity":1,"rating":0,"purchased":true,
             "isWeight":false,"isImportant":false}
          ]}
        ]}
        """.utf8)

        await #expect(throws: ShoppingListArchiveError.invalidReference) {
            try await serializer.importBackup(data: data)
        }
        #expect(repository.importShoppingListsCallCount == 0)
    }

    @Test("An invalid item in the second list rolls back both lists and new catalog entries")
    func rejectedBackupRollsBackChanges() async throws {
        let repository = ShoppingDataStore(modelContainer: try makeInMemoryContainer())
        let serializer = ShoppingListSerializer(repository: repository)
        let backup = Data("""
        {"version":3,"lists":[
          {"name":"First","date":"1970-01-01T00:00:00Z","items":[
            {"good":"Milk","store":"Market","price":3,"quantity":1,"purchased":true,"isWeight":false,"isImportant":false}
          ]},
          {"name":"Second","date":"1970-01-01T00:00:00Z","items":[
            {"good":" ","store":"","price":1,"quantity":1,"purchased":false,"isWeight":false,"isImportant":true}
          ]}
        ]}
        """.utf8)

        await #expect(throws: ShoppingError.invalidShoppingItemName) {
            try await serializer.importBackup(data: backup)
        }
        #expect(try await repository.getShoppingLists().isEmpty)
        #expect(try await repository.getGoods(search: "", limit: nil).isEmpty)
        #expect(try await repository.getStores(search: "", limit: nil).isEmpty)
    }
}

struct ShoppingDecimalTests {
    @Test("Localized input round-trips without grouping or rounding")
    func localizedDecimals() throws {
        let amount = try #require(Decimal(string: "1234.123456789012345", locale: Locale(identifier: "en_US_POSIX")))
        let english = Locale(identifier: "en_US")
        let french = Locale(identifier: "fr_FR")

        #expect(ShoppingDecimal.format(amount, locale: english) == "1234.123456789012345")
        #expect(ShoppingDecimal.format(amount, locale: french) == "1234,123456789012345")
        #expect(ShoppingDecimal.parse(" 1234.123456789012345 ", locale: english) == amount)
        #expect(ShoppingDecimal.parse("1234,123456789012345", locale: french) == amount)
    }

    @Test("Invalid input never saves a numeric prefix")
    func invalidInput() {
        let english = Locale(identifier: "en_US")
        let french = Locale(identifier: "fr_FR")

        #expect(ShoppingDecimal.parse("", locale: english) == nil)
        #expect(ShoppingDecimal.parse("1.2.3", locale: english) == nil)
        #expect(ShoppingDecimal.parse("12kg", locale: english) == nil)
        #expect(ShoppingDecimal.parse("1,25", locale: english) == nil)
        #expect(ShoppingDecimal.parse("1.25", locale: french) == nil)
    }
}
