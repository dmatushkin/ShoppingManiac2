import Combine
import CoreData
import Foundation
import SwiftData
import Testing
@testable import ShoppingManiac

/// Two independent coordinators exercise the local side of a sync without an iCloud account.
@MainActor
struct CloudSyncTests {
    private nonisolated struct SyncEvent: CloudKitEvent {
        let identifier: UUID
        let type: NSPersistentCloudKitContainer.EventType
        let endDate: Date?

        func post(to center: NotificationCenter, from container: NSPersistentCloudKitContainer? = nil) {
            center.post(
                name: NSPersistentCloudKitContainer.eventChangedNotification,
                object: container,
                userInfo: [NSPersistentCloudKitContainer.eventNotificationUserInfoKey: self]
            )
        }
    }

    private func withStores(_ test: (AppDependencies, AppDependencies) async throws -> Void) async throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "ShoppingManiac.sqlite")
        let first = AppDependencies(container: try makeFileBackedContainer(url: url))
        let second = AppDependencies(container: try makeFileBackedContainer(url: url))
        try await test(first, second)
    }

    private func milk() -> ShoppingListItemDetails {
        ShoppingListItemDetails(
            name: "Milk", amount: 1, store: "Market", isWeight: false,
            price: 2, isImportant: false, isPurchased: false, rating: 0
        )
    }

    @Test("Changes cross coordinators in both directions without invalidating the writer's own cache")
    func refreshAcrossCoordinators() async throws {
        try await withStores { first, second in
            let a = ShoppingModel(repository: first.store, changes: first.changes, toasts: first.toasts)
            let b = ShoppingModel(repository: second.store, changes: second.changes, toasts: second.toasts)
            await a.lists.loadIfNeeded()
            await b.lists.loadIfNeeded()
            let list = try await first.store.addShoppingList(name: "Shared", date: Date())
            await drainNotifications()
            #expect(a.lists.query.revision == 0)
            #expect(b.lists.query.revision == 1)
            await b.lists.loadIfNeeded()
            #expect(b.lists.items == [list])

            await a.lists.refresh()
            try await second.store.removeShoppingList(list)
            await drainNotifications()
            #expect(a.lists.query.revision == 1)
            #expect(b.lists.query.revision == 1)
            await a.lists.loadIfNeeded()
            #expect(a.lists.items.isEmpty)
        }
    }

    @Test("Resuming after a missed store notification refreshes lists and repairs searchable keys")
    func missedBackgroundChange() async throws {
        let app = AppDependencies(container: try makeInMemoryContainer())
        let model = ShoppingModel(repository: app.store, changes: app.changes, toasts: app.toasts)
        await model.lists.loadIfNeeded()
        #expect(try await app.store.getGoods(search: "").isEmpty)

        try await app.store.simulateMissedImport()
        await drainNotifications()
        #expect(model.lists.query.revision == 0)
        #expect(try await app.store.getGoods(search: "Kiwi").isEmpty)

        app.refreshAfterBackground()
        await model.lists.loadIfNeeded()
        #expect(model.lists.items.map(\.name) == ["Weekend"])
        #expect(try await app.store.getGoods(search: "Kiwi").map(\.name) == ["Kiwi"])
    }

    @Test("Only the importing store refreshes on committed batches and at completion")
    func committedBatches() throws {
        let center = NotificationCenter()
        let container = NSPersistentCloudKitContainer(name: "Local", managedObjectModel: NSManagedObjectModel())
        let store = try container.persistentStoreCoordinator.addPersistentStore(
            type: .inMemory, at: URL.temporaryDirectory.appending(path: UUID().uuidString)
        )
        let url = try #require(store.url?.standardizedFileURL)
        let otherURL = url.appendingPathExtension("other")
        var refreshes = 0
        let observed = CloudImportProgress.changes(in: [url], center: center).sink { refreshes += 1 }
        let unrelated = CloudImportProgress.changes(in: [otherURL], center: center).sink {
            Issue.record("An import in another store triggered a refresh")
        }
        defer {
            observed.cancel()
            unrelated.cancel()
        }
        func commit(_ url: URL) {
            center.post(name: .NSPersistentStoreRemoteChange, object: nil, userInfo: [NSPersistentStoreURLKey: url])
        }

        let id = UUID()
        center.post(name: NSPersistentCloudKitContainer.eventChangedNotification, object: container)
        SyncEvent(identifier: id, type: .setup, endDate: Date()).post(to: center, from: container)
        SyncEvent(identifier: id, type: .export, endDate: nil).post(to: center, from: container)
        commit(url)
        #expect(refreshes == 0)

        SyncEvent(identifier: id, type: .import, endDate: nil).post(to: center, from: container)
        center.post(name: .NSPersistentStoreRemoteChange, object: nil)
        commit(otherURL)
        #expect(refreshes == 0)
        commit(url)
        #expect(refreshes == 1)
        SyncEvent(identifier: id, type: .import, endDate: Date()).post(to: center, from: container)
        #expect(refreshes == 2)
        commit(url)
        #expect(refreshes == 2)
    }

    @Test("An import completion without a start invalidates stale catalog keys before the next search")
    func importInvalidatesCatalog() async throws {
        try await withStores { app, _ in
            let center = NotificationCenter()
            let subscription = app.store.externalChanges(center: center).sink { }
            defer { subscription.cancel() }

            try await app.store.simulateMissedImport()
            #expect(try await app.store.getGoods(search: "Kiwi").isEmpty)
            SyncEvent(identifier: UUID(), type: .import, endDate: Date()).post(to: center)
            #expect(try await app.store.getGoods(search: "Kiwi").map(\.name) == ["Kiwi"])
        }
    }

    @Test("An overlapping import stays active and a missed start still refreshes on completion")
    func overlappingImports() {
        var progress = CloudImportProgress()
        let first = UUID()
        let second = UUID()
        progress.receive(.finished(UUID()))
        #expect(progress.shouldRefresh)
        progress.receive(.started(first))
        progress.receive(.started(second))
        progress.receive(.finished(first))
        progress.receive(.committed)
        #expect(progress.shouldRefresh)
        progress.receive(.finished(second))
        progress.receive(.committed)
        #expect(!progress.shouldRefresh)
    }

    @Test("Externally changed lookup keys are repaired before search and reuse without merging records")
    func externalKeys() async throws {
        try await withStores { first, second in
            _ = try await first.store.getGoods(search: "")
            let peer = ModelContext(second.store.modelContainer)
            let category = Category(name: "Ice")
            category.canonicalName = "ıce"
            let product = Good(name: "Milk", category: category)
            product.canonicalName = ""
            let market = Store(name: "Market")
            market.canonicalName = "stale"
            peer.insert(category)
            peer.insert(product)
            peer.insert(market)
            try peer.save()
            await drainNotifications()

            #expect(try await first.store.getGoods(search: "MILK").map(\.name) == ["Milk"])
            #expect(try await first.store.getStores(search: "market").map(\.name) == ["Market"])
            #expect(try await first.store.getCategories(search: "ice").map(\.name) == ["Ice"])
            let list = try await first.store.addShoppingList(name: "Shopping", date: Date())
            try await first.store.addShoppingListItem(list: list, details: milk())
            let row = try #require(try await first.store.getShoppingListItems(list: list).first)
            #expect(row.category == "Ice")
            #expect(try await second.store.getGoods(search: "").count == 1)
            #expect(try await second.store.getStores(search: "").count == 1)
        }
    }

    @Test("A warmed list and its backup see external renames and a removed ordering row")
    func staleRelationships() async throws {
        try await withStores { first, second in
            let a = first.store
            let b = second.store
            let good = try await a.saveGood(item: nil, name: "Milk", category: "Dairy")
            let shop = try await a.saveStore(item: nil, name: "Market", categories: [.init(name: "Dairy")])
            let list = try await a.addShoppingList(name: "Weekly", date: Date())
            try await a.addShoppingListItem(list: list, details: milk())
            #expect(try await a.getStoreCategories(item: shop).count == 1)
            #expect(try await a.getShoppingListItems(list: list).first?.categoryStoreOrder == 0)
            _ = try await a.archiveSnapshot(for: list)

            _ = try await b.saveGood(item: good, name: "Oat", category: "Dairy")
            _ = try await b.saveStore(item: shop, name: "Local", categories: [])
            #expect(try await a.getStoreCategories(item: shop).isEmpty)
            let row = try #require(try await a.getShoppingListItems(list: list).first)
            #expect(row.title == "Oat" && row.store == "Local")
            #expect(row.categoryStoreOrder == nil)
            let backup = try await a.archiveSnapshot(for: nil)
            let saved = try #require(backup.first?.items.first?.details)
            #expect(saved.name == "Oat" && saved.store == "Local")
        }
    }

    @Test("A category-only edit preserves a remote rename and a second rename reports a conflict")
    func competingRenames() async throws {
        try await withStores { first, second in
            let good = try await first.store.saveGood(item: nil, name: "Milk", category: "Dairy")
            _ = try await second.store.saveGood(item: good, name: "Oat", category: "Dairy")
            let updated = try await first.store.saveGood(item: good, name: "Milk", category: "Drinks")
            #expect(updated.name == "Oat")
            #expect(updated.category == "Drinks")
            await #expect(throws: ShoppingError.catalogNameChanged) {
                try await first.store.saveGood(item: good, name: "Soy", category: "Dairy")
            }
            #expect(try await second.store.getGoods(search: "") == [updated])
        }
    }

    @Test("Two taps on the same unchecked snapshot both mean purchased")
    func simultaneousPurchase() async throws {
        try await withStores { first, second in
            let list = try await first.store.addShoppingList(name: "Weekly", date: Date())
            try await first.store.addShoppingListItem(list: list, details: milk())
            let before = try #require(try await first.store.getShoppingListItems(list: list).first)
            try await second.store.togglePurchasedShoppingListItem(item: before)
            try await first.store.togglePurchasedShoppingListItem(item: before)
            let after = try #require(try await second.store.getShoppingListItems(list: list).first)
            #expect(after.isPurchased)
            try await first.store.togglePurchasedShoppingListItem(item: after)
            #expect(try await second.store.getShoppingListItems(list: list).first?.isPurchased == false)
        }
    }

    @Test("Physical deletion on another coordinator reports a missing record without dereferencing a fault")
    func removedWhileEditing() async throws {
        try await withStores { first, second in
            let good = try await first.store.saveGood(item: nil, name: "Milk", category: "")
            let list = try await first.store.addShoppingList(name: "Weekly", date: Date())
            let context = ModelContext(second.store.modelContainer)
            context.delete(try #require(try context.fetch(FetchDescriptor<Good>()).first))
            context.delete(try #require(try context.fetch(FetchDescriptor<ShoppingList>()).first))
            try context.save()
            await #expect(throws: ShoppingError.unableToGetGood) {
                try await first.store.saveGood(item: good, name: "Oat", category: "")
            }
            await #expect(throws: ShoppingError.unableToGetShoppingList) {
                try await first.store.getShoppingListItems(list: list)
            }
        }
    }
}

private extension ShoppingDataStore {
    /// Use the excluded writer context to commit a legacy key without publishing an external save.
    func simulateMissedImport() throws {
        try write {
            let good = Good(name: "Kiwi")
            good.canonicalName = ""
            operationContext.insert(good)
            operationContext.insert(ShoppingList(name: "Weekend"))
        }
    }
}
