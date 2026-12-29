import Combine
import Foundation
import Observation

/// Owns the cached results of one searchable list.
@MainActor
@Observable
final class ListResults<Item: Identifiable & Sendable> {
    /// Only changes to this tab or its search should restart its load task.
    struct Query: Equatable {
        var search = ""
        var revision = 0
    }

    var query = Query()

    /// Keep the detail available while a search or refresh replaces the rows.
    var selection: Item?

    /// Navigation links refer to stable IDs, even when two rows have the same title.
    var selectedID: Item.ID? {
        get { selection?.id }
        set {
            guard newValue != selectedID else { return }
            selection = newValue.flatMap { id in items.first { $0.id == id } }
        }
    }

    private(set) var items: [Item] = []
    private(set) var loadError: String?
    @ObservationIgnored private var loadedQuery: Query?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var subscription: AnyCancellable?

    private let changes: AppChanges
    private let section: AppChanges.Change
    private let toasts: ToastCenter
    private let fetch: (String) async throws -> [Item]
    private let remove: (Item) async throws -> Void

    init(
        changes: AppChanges,
        section: AppChanges.Change,
        toasts: ToastCenter,
        fetch: @escaping (String) async throws -> [Item],
        remove: @escaping (Item) async throws -> Void
    ) {
        self.changes = changes
        self.section = section
        self.toasts = toasts
        self.fetch = fetch
        self.remove = remove
    }

    func refresh() async {
        loadedQuery = nil
        await loadIfNeeded()
    }

    /// Reuse the last successful query when navigating back to a clean tab.
    func loadIfNeeded() async {
        if subscription == nil {
            subscription = changes.publisher(for: section).sink { [weak self] in
                self?.query.revision += 1
            }
        }
        let request = query
        guard request != loadedQuery else { return }
        generation += 1
        let current = generation
        loadError = nil
        do {
            let result = try await fetch(request.search)
            guard !Task.isCancelled, current == generation, request == query else { return }
            items = result
            if let selection {
                if let updated = result.first(where: { $0.id == selection.id }) {
                    self.selection = updated
                } else if request.search.isEmpty {
                    self.selection = nil
                }
            }
            loadedQuery = request
        } catch {
            guard !Task.isCancelled, current == generation, request == query else { return }
            loadError = error.localizedDescription
            loadedQuery = nil
            items = []
        }
    }

    /// Delete the selected records even if a search finishes while deleting.
    func delete(_ selection: [Item]) async {
        var didDelete = false
        do {
            for item in selection {
                try await remove(item)
                if selectedID == item.id { self.selection = nil }
                didDelete = true
            }
        } catch {
            toasts.showError(error, fallback: "Unable to delete item")
        }
        if didDelete {
            changes.send(section == .categories ? [.categories, .goods] : [section])
        }
    }
}
