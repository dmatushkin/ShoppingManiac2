import Combine
import Foundation
import SwiftData
import Testing
@testable import ShoppingManiac

@MainActor
struct AppChangesTests {
    @Test("A second context invalidates warm caches, the app writer and other containers do not")
    func externalSave() async throws {
        let container = try makeInMemoryContainer()
        let app = AppDependencies(container: container)
        let model = ShoppingModel(repository: app.store, changes: app.changes, toasts: app.toasts)
        await model.lists.loadIfNeeded()
        let original = model.lists.query
        _ = try await app.store.saveGood(item: nil, name: "Bread", category: "")
        let unrelated = ModelContext(try makeInMemoryContainer())
        unrelated.insert(ShoppingList(name: "Other store"))
        try unrelated.save()
        await drainNotifications()
        #expect(model.lists.query == original)

        let external = ModelContext(container)
        external.insert(ShoppingList(name: "External"))
        try external.save()
        await drainNotifications()
        #expect(model.lists.query.revision == original.revision + 1)
        await model.lists.loadIfNeeded()
        #expect(model.lists.items.map(\.name) == ["External"])
        let changed = try #require(try external.fetch(FetchDescriptor<ShoppingList>()).first)
        changed.name = "Updated"
        try external.save()
        await drainNotifications()
        await model.lists.loadIfNeeded()
        #expect(model.lists.items.map(\.name) == ["Updated"])
    }

    @Test("Pull to refresh and returning from the background bypass only stale results")
    func refresh() async {
        let repository = StubRepository()
        let changes = AppChanges()
        let model = ShoppingModel(repository: repository, changes: changes, toasts: ToastCenter())
        await model.lists.loadIfNeeded()
        repository.shoppingLists = [makeList(name: "Pulled")]
        await model.lists.loadIfNeeded()
        #expect(repository.getShoppingListsCallCount == 1)
        await model.lists.refresh()
        #expect(model.lists.items.map(\.name) == ["Pulled"])
        repository.shoppingLists = [makeList(name: "Foreground")]
        changes.invalidateAll()
        await model.lists.loadIfNeeded()
        await model.lists.loadIfNeeded()
        #expect(model.lists.items.map(\.name) == ["Foreground"])
        #expect(repository.getShoppingListsCallCount == 3)
    }

    @Test("ToastMessage drops empty detail values")
    func toastMessageDropsEmptyDetail() {
        let message = ToastMessage.error("Failed", detail: "")

        #expect(message.detail == nil)
        #expect(message.title == "Failed")
        #expect(message.style == .error)
    }

    @Test("Only affected screens receive changes")
    func targetedChanges() {
        let changes = AppChanges()
        var lists = 0
        var goods = 0
        var subscriptions = Set<AnyCancellable>()
        changes.publisher(for: .shoppingLists).sink { lists += 1 }.store(in: &subscriptions)
        changes.publisher(for: .goods).sink { goods += 1 }.store(in: &subscriptions)
        changes.send([.shoppingLists])
        #expect(lists == 1)
        #expect(goods == 0)
        changes.send([.goods, .stores])
        #expect(lists == 1)
        #expect(goods == 1)
    }

    @Test("ToastCenter publishes success and error toasts")
    func publishesToasts() throws {
        let sut = ToastCenter()
        var messages: [ToastMessage] = []
        var cancellables = Set<AnyCancellable>()
        sut.toastMessages
            .sink { messages.append($0) }
            .store(in: &cancellables)

        sut.showSuccess("Saved", detail: "Groceries")
        sut.showError(TestFailure.requested("Disk full"), fallback: "Unable to save")

        #expect(messages.count == 2)
        let success = try #require(messages.first)
        let error = try #require(messages.last)
        #expect(success.style == .success)
        #expect(success.title == "Saved")
        #expect(success.detail == "Groceries")
        #expect(error.style == .error)
        #expect(error.title == "Unable to save")
        #expect(error.detail == "Disk full")
    }
}
