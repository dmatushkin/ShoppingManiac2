import SwiftUI

struct ShoppingScreen: View {
    @State private var model: ShoppingModel
    @State private var path: [ShoppingListModel] = []
    private let repository: any ShoppingListRepository
    private let catalog: any CatalogRepository
    private let exporter: any ShoppingListExporting
    private let changes: AppChanges
    private let toasts: ToastCenter

    init(
        repository: any ShoppingListRepository, catalog: any CatalogRepository,
        exporter: any ShoppingListExporting, changes: AppChanges, toasts: ToastCenter
    ) {
        self.repository = repository
        self.catalog = catalog
        self.exporter = exporter
        self.changes = changes
        self.toasts = toasts
        _model = State(initialValue: ShoppingModel(repository: repository, changes: changes, toasts: toasts))
    }

    var body: some View {
        NavigationStack(path: $path) {
            ListResultsView(
                model: model.lists, rowTitle: \.title, title: "Shopping lists",
                icon: "cart", emptyDescription: "Tap Add List to create your first shopping list."
            )
            .listStyle(.grouped)
            .navigationDestination(for: ShoppingListModel.self) { item in
                ShoppingListView(
                    list: item, repository: repository, catalog: catalog, exporter: exporter,
                    changes: changes, toasts: toasts
                )
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Add List", systemImage: "plus") {
                        model.showAddSheet = true
                    }
                    .accessibilityIdentifier("shopping.addListButton")
                }
            }
        }
        .sheet(isPresented: $model.showAddSheet, onDismiss: model.cancelAddingItem) {
            AddShoppingListView(model: model)
        }
        .onChange(of: model.itemToOpen) { _, item in
            guard let item else { return }
            path.append(item)
            model.itemToOpen = nil
        }
    }
}
