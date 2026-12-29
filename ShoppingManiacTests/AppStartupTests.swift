import Combine
#if os(iOS)
import FactoryKit
#endif
import Foundation
import SwiftData
import Testing
@testable import ShoppingManiac

@MainActor
struct AppStartupTests {
    #if os(iOS)
    @Test("The iOS unit-test host never opens the app's CloudKit store")
    func isolatedTestHost() throws {
        guard case .ready(let app) = Container.shared.startup().state else {
            Issue.record("Expected an isolated host store")
            return
        }
        let configuration = try #require(app.store.modelContainer.configurations.first)
        #expect(configuration.isStoredInMemoryOnly)
        #expect(configuration.cloudKitContainerIdentifier == nil)
    }
    #endif

    @Test("An open failure prevents writes until Retry opens the real store")
    func retryOpen() throws {
        let container = try makeInMemoryContainer()
        var attempts = 0
        let startup = AppStartup {
            attempts += 1
            if attempts == 1 { throw TestFailure.requested("Disk unavailable") }
            return container
        }
        guard case .unavailable(let error) = startup.state else {
            Issue.record("Opening a temporary store would hide the failure")
            return
        }
        #expect(error == "Disk unavailable")
        startup.retry()
        guard case .ready(let dependencies) = startup.state else {
            Issue.record("Retry did not open the library")
            return
        }
        #expect(dependencies.store.modelContainer === container)
        startup.retry()
        #expect(attempts == 2)
    }

    @Test("Opening a shared list publishes changes only after successful import")
    func importList() async throws {
        try await checkImport(.list)
    }

    @Test("Opening a backup publishes changes only after successful import")
    func importBackup() async throws {
        try await checkImport(.backup)
    }

    @Test("Unsupported documents and remote URLs are rejected without changing the library")
    func unsupportedImport() async throws {
        let app = AppDependencies(container: try makeInMemoryContainer())
        let original = try await app.store.addShoppingList(name: "Existing", date: Date())
        var messages: [ToastMessage] = []
        let subscription = app.toasts.toastMessages.sink { messages.append($0) }
        defer { subscription.cancel() }

        await app.importFile(URL.temporaryDirectory.appending(path: "notes.txt"))
        await app.importFile(try #require(URL(string: "https://example.invalid/shared.smbackup")))

        #expect(messages.map(\.style) == [.error, .error])
        #expect(messages.map(\.title) == ["Unsupported file", "Unsupported file"])
        #expect(messages.map(\.detail) == ["notes.txt", "shared.smbackup"])
        #expect(try await app.store.getShoppingLists() == [original])
    }

    private func checkImport(_ format: ExportedList.Format) async throws {
        let app = AppDependencies(container: try makeInMemoryContainer())
        let url = URL.temporaryDirectory.appending(path: UUID().uuidString).appendingPathExtension(format.rawValue)
        defer { try? FileManager.default.removeItem(at: url) }
        var messages: [ToastMessage] = []
        var changes: [AppChanges.Change] = []
        var subscriptions = Set<AnyCancellable>()
        app.toasts.toastMessages.sink { messages.append($0) }.store(in: &subscriptions)
        for section in [AppChanges.Change.shoppingLists, .goods, .stores, .categories, .items] {
            app.changes.publisher(for: section).sink { changes.append(section) }.store(in: &subscriptions)
        }

        try Data("invalid".utf8).write(to: url)
        await app.importFile(url)
        #expect(messages.last?.style == .error)
        #expect(changes.isEmpty)
        #expect(try await app.store.getShoppingLists().isEmpty)

        let list = """
        {"name":"Weekly","date":"1970-01-01T00:00:00Z","items":[
          {"good":"Milk","store":"Market","price":12.345,"quantity":0.125,
           "purchased":false,"isWeight":true,"isImportant":true,"rating":4}
        ]}
        """
        let json = format == .list ? list : #"{"lists":[\#(list)]}"#
        try Data(json.utf8).write(to: url)
        await app.importFile(url)

        #expect(messages.map(\.style) == [.error, .success])
        #expect(changes.count == 3)
        #expect(Set(changes) == [.shoppingLists, .goods, .stores])
        let lists = try await app.store.getShoppingLists()
        #expect(lists.map(\.name) == ["Weekly"])
        let restored = try #require(lists.first)
        let items = try await app.store.getShoppingListItems(list: restored)
        #expect(items.map(\.rating) == [4])
        #expect(items.map(\.title) == ["Milk"])
    }
}
