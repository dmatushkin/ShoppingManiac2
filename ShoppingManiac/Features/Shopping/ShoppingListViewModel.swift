import Foundation
import Observation

@MainActor
@Observable
final class ShoppingListViewModel {
    let list: ShoppingListModel
    var showAddSheet = false
    var showShareSheet = false
    var itemToShow: ShoppingListItemModel?
    var dataToShare: ExportedList?
    private(set) var output = ShoppingListOutput(sections: [], items: [])
    private(set) var isLoading = false
    private(set) var isSaving = false
    private(set) var saveError: String?
    private(set) var refreshError: String?

    private let repository: any ShoppingListRepository
    private let exporter: any ShoppingListExporting
    private let changes: AppChanges
    private let toasts: ToastCenter
    private let sorter = ShoppingListSorter()
    @ObservationIgnored private var request = 0

    init(
        list: ShoppingListModel, repository: any ShoppingListRepository,
        exporter: any ShoppingListExporting, changes: AppChanges, toasts: ToastCenter
    ) {
        self.list = list
        self.repository = repository
        self.exporter = exporter
        self.changes = changes
        self.toasts = toasts
    }

    /// The local write has committed before any dependent screen is refreshed.
    func save(_ details: ShoppingListItemDetails, editing item: ShoppingListItemModel?) async {
        guard !isSaving, showAddSheet || itemToShow != nil else { return }
        isSaving = true
        do {
            defer { isSaving = false }
            if let item {
                try await repository.editShoppingListItem(item: item, details: details)
            } else {
                try await repository.addShoppingListItem(list: list, details: details)
            }
        } catch {
            saveError = error.localizedDescription
            return
        }

        closeEditor()
        var affected = Set<AppChanges.Change>()
        if details.changesGood(from: item) { affected.insert(.goods) }
        if details.changesStore(from: item), !details.store.shoppingNormalizedName.isEmpty { affected.insert(.stores) }
        if !affected.isEmpty { changes.send(affected) }
        await reload()
    }

    func closeEditor() {
        saveError = nil
        showAddSheet = false
        itemToShow = nil
    }

    func removeShoppingListItem(item: ShoppingListItemModel) async {
        do {
            try await repository.removeShoppingListItem(item: item)
            await reload()
        } catch {
            toasts.showError(error, fallback: "Unable to delete item")
        }
    }

    func togglePurchased(item: ShoppingListItemModel) async {
        do {
            try await repository.togglePurchasedShoppingListItem(item: item)
            await reload()
        } catch {
            toasts.showError(error, fallback: "Unable to update item")
        }
    }

    func reload() async {
        request += 1
        let current = request
        do {
            let items = try await repository.getShoppingListItems(list: list)
            guard !Task.isCancelled, request == current else { return }
            output = sorter.sort(items)
            refreshError = nil
        } catch {
            guard !Task.isCancelled, request == current else { return }
            refreshError = error.localizedDescription
        }
    }

    func shareByFile() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let file = try await exporter.exportList(listModel: list)
            try Task.checkCancellation()
            dataToShare = file
        } catch is CancellationError {
        } catch {
            toasts.showError(error, fallback: "Unable to prepare export")
        }
    }
}
