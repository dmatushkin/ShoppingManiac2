import SwiftUI

struct StoresScreen: View {
    let repository: any CatalogRepository
    let changes: AppChanges
    let toasts: ToastCenter

    var body: some View {
        CatalogListView(
            model: ListResults<StoresItemModel>(
                changes: changes,
                section: .stores,
                toasts: toasts,
                fetch: { try await repository.getStores(search: $0) },
                remove: { try await repository.removeStore(item: $0) }
            ),
            title: "Stores",
            icon: "storefront",
            emptyDescription: "Tap Add Item to create stores.",
            addIdentifier: "stores.addButton"
        ) { item in
            CatalogEditorModel(target: .store(item), repository: repository, changes: changes)
        }
    }
}
