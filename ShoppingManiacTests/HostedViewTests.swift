#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import ShoppingManiac

@MainActor
struct HostedViewTests {
    @Test("Retry on the startup error screen opens the intended store")
    func startupFailure() async throws {
        let container = try makeInMemoryContainer()
        var attempts = 0
        let startup = AppStartup {
            attempts += 1
            if attempts == 1 { throw TestFailure.requested("Storage unavailable") }
            return container
        }
        try await withRetryButton(in: AppRootView(startup: startup)) { retry in
            #expect(attempts == 1)
            retry()
            #expect(attempts == 2)
            guard case .ready(let app) = startup.state else {
                Issue.record("Retry did not open the library")
                return
            }
            #expect(app.store.modelContainer === container)
        }
    }

    @Test("Retry on a failed list query clears the error and loads the recovered rows")
    func failedListQuery() async throws {
        let repository = StubRepository()
        repository.getShoppingListsError = TestFailure.requested("Read failed")
        let model = ShoppingModel(repository: repository, changes: AppChanges(), toasts: ToastCenter())
        let results = ListResultsView(
            model: model.lists, rowTitle: \.title, title: "Shopping lists",
            emptyState: ListEmptyState(title: "No shopping lists", icon: "cart", actionTitle: "Create list") {},
            isExpanded: false
        )
        try await withRetryButton(in: results) { retry in
            #expect(model.lists.loadError == "Read failed")
            repository.getShoppingListsError = nil
            repository.shoppingLists = [makeList(name: "Recovered")]
            retry()
            try await waitUntil("The recovered lists should be visible") { !model.lists.items.isEmpty }
            #expect(model.lists.items == repository.shoppingLists)
            #expect(model.lists.loadError == nil)
            #expect(repository.getShoppingListsCallCount == 2)
        }
    }

    @Test("A store change refreshes an open list after a read failure")
    func failedItemQuery() async throws {
        let repository = StubRepository()
        let list = makeList()
        let changes = AppChanges()
        repository.getShoppingListItemsError = TestFailure.requested("Unavailable")
        let view = ShoppingListView(
            list: list, repository: repository, catalog: repository, exporter: StubShoppingListExporter(),
            changes: changes, toasts: ToastCenter()
        )
        try await withHostedView(view) {
            try await waitUntil("The list should load when opened") { repository.getShoppingListItemsCallCount > 0 }
            changes.send([.goods])
            await drainNotifications()
            #expect(repository.getShoppingListItemsCallCount == 1)
            repository.getShoppingListItemsError = nil
            repository.itemsByListID[list.id] = [makeShoppingItem()]
            changes.send([.items])
            try await waitUntil("The item change should trigger a fresh query") { repository.getShoppingListItemsCallCount >= 2 }
            #expect(repository.getShoppingListItemsCallCount == 2)
        }
    }

    /// The error states have a single unstyled action. Capture the SwiftUI
    /// button's real trigger without reaching into private view hierarchies.
    private struct RetryButton: PrimitiveButtonStyle {
        let appeared: (@escaping () -> Void) -> Void

        func makeBody(configuration: Configuration) -> some View {
            configuration.label.onAppear {
                appeared { configuration.trigger() }
            }
        }
    }

    private func withRetryButton(
        in content: some View, perform action: (() -> Void) async throws -> Void
    ) async throws {
        var retry: (() -> Void)?
        let view = content.buttonStyle(RetryButton { retry = $0 })
        defer { retry = nil }
        try await withHostedView(view) {
            try await waitUntil("A retry button should appear") { retry != nil }
            let trigger = try #require(retry)
            try await action(trigger)
        }
    }

    private func withHostedView(_ view: some View, perform action: () async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: view)
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        window.isHidden = false
        window.layoutIfNeeded()
        try await action()
    }

    private func waitUntil(_ message: Comment, _ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(3)
        while !condition(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(condition(), message)
    }
}
#endif
