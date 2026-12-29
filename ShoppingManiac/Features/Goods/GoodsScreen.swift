import SwiftUI

struct GoodsScreen: View {
    let repository: any CatalogRepository
    let changes: AppChanges
    let toasts: ToastCenter

    var body: some View {
        CatalogListView(
            model: ListResults<GoodsItemModel>(
                changes: changes,
                section: .goods,
                toasts: toasts,
                fetch: { try await repository.getGoods(search: $0) },
                remove: { try await repository.removeGood(item: $0) }
            ),
            title: "Goods",
            icon: "bag",
            emptyDescription: "Tap Add Item to create reusable goods.",
            addIdentifier: "goods.addButton"
        ) { item in
            CatalogEditorModel(target: .good(item), repository: repository, changes: changes)
        }
    }
}
