import SwiftUI

/// The shared search, navigation and deletion controls for catalog tabs.
struct CatalogListView<Item: CatalogItem, Editor: View>: View {
    @State var model: ListResults<Item>
    let title: String
    let icon: String
    let emptyDescription: String
    let addIdentifier: String
    @ViewBuilder let editor: (Item?) -> Editor

    @State private var isAdding = false

    var body: some View {
        NavigationStack {
            ListResultsView(model: model, rowTitle: \.name, title: title, icon: icon, emptyDescription: emptyDescription)
                .listStyle(.plain)
                .searchable(text: $model.query.search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search")
                .navigationDestination(for: Item.self) { item in
                    editor(item)
                }
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Add Item", systemImage: "plus") {
                            isAdding = true
                        }
                        .accessibilityIdentifier(addIdentifier)
                    }
                }
        }
        .sheet(isPresented: $isAdding) { editor(nil) }
    }
}
