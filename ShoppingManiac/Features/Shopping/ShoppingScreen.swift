import SwiftUI

struct ShoppingScreen: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var model: ShoppingModel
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
        let isExpanded = horizontalSizeClass == .regular
        let emptyState = ListEmptyState(title: "No shopping lists", icon: "cart", actionTitle: "Create list") {
            model.showAddSheet = true
        }
        NavigationSplitView {
            ListResultsView(
                model: model.lists, rowTitle: \.title, title: "Shopping lists",
                emptyState: emptyState, isExpanded: isExpanded
            )
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Add List", systemImage: "plus") {
                        model.showAddSheet = true
                    }
                    .accessibilityIdentifier("shopping.addListButton")
                }
            }
        } detail: {
            if let list = model.lists.selection {
                ShoppingListView(
                    list: list, repository: repository, catalog: catalog, exporter: exporter,
                    changes: changes, toasts: toasts
                )
                .modifier(SplitViewBackButton(isExpanded: isExpanded))
                .id(list.id)
            } else if model.lists.items.isEmpty {
                Color("backgroundColor").ignoresSafeArea()
                    .overlay {
                        if isExpanded && model.lists.loadError == nil { emptyState }
                    }
            } else {
                ContentUnavailableView("Select a shopping list", systemImage: "cart")
                    .background(Color("backgroundColor").ignoresSafeArea())
            }
        }
        .navigationSplitViewStyle(.balanced)
        .sheet(isPresented: $model.showAddSheet, onDismiss: model.cancelAddingItem) {
            AddShoppingListView(model: model)
        }
    }
}
