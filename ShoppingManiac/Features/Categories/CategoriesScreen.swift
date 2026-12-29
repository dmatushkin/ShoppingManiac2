import SwiftUI

struct CategoriesScreen: View {
    let repository: any CatalogRepository
    let changes: AppChanges
    let toasts: ToastCenter

    var body: some View {
        CatalogListView(
            model: ListResults<CategoriesItemModel>(
                changes: changes,
                section: .categories,
                toasts: toasts,
                fetch: { try await repository.getCategories(search: $0) },
                remove: { try await repository.removeCategory(item: $0) }
            ),
            title: "Categories",
            icon: "folder",
            emptyDescription: "Tap Add Item to create categories.",
            addIdentifier: "categories.addButton"
        ) { item in
            CatalogEditorModel(target: .category(item), repository: repository, changes: changes)
        }
    }
}
