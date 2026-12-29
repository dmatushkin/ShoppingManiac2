import Foundation
import Observation

@MainActor
@Observable
final class ShoppingModel {
    let lists: ListResults<ShoppingListModel>
    var showAddSheet = false
    var itemToOpen: ShoppingListModel?
    private(set) var isSaving = false
    private(set) var saveError: String?
    private let repository: any ShoppingListRepository
    private let changes: AppChanges

    init(repository: any ShoppingListRepository, changes: AppChanges, toasts: ToastCenter) {
        self.repository = repository
        self.changes = changes
        lists = ListResults(
            changes: changes,
            section: .shoppingLists,
            toasts: toasts,
            fetch: { _ in try await repository.getShoppingLists() },
            remove: { try await repository.removeShoppingList($0) }
        )
    }

    func addItem(name: String) async {
        guard !isSaving, showAddSheet else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let item = try await repository.addShoppingList(name: name, date: Date())
            cancelAddingItem()
            itemToOpen = item
            changes.send([.shoppingLists])
        } catch {
            saveError = error.localizedDescription
        }
    }

    func cancelAddingItem() {
        saveError = nil
        showAddSheet = false
    }
}
