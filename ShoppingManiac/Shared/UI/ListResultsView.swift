import SwiftUI

/// Displays a snapshot of the rows, including the ones targeted by a swipe.
struct ListResultsView<Item: Identifiable & Hashable & Sendable>: View {
    let model: ListResults<Item>
    let rowTitle: KeyPath<Item, String>
    let title: String
    let icon: String
    let emptyDescription: String

    var body: some View {
        let rows = model.items
        List {
            ForEach(rows) { item in
                NavigationLink(value: item) {
                    Text(item[keyPath: rowTitle])
                }
                .listRowBackground(Color("backgroundColor"))
            }
            .onDelete { offsets in
                let selection = offsets.map { rows[$0] }
                Task { await model.delete(selection) }
            }
        }
        .overlay {
            if let error = model.loadError {
                LoadErrorView(title: "Unable to load \(title.lowercased())", reason: error) {
                    model.query.revision += 1
                }
            } else if rows.isEmpty {
                if model.query.search.isEmpty {
                    ContentUnavailableView("No \(title.lowercased())", systemImage: icon, description: Text(emptyDescription))
                } else {
                    ContentUnavailableView.search
                }
            }
        }
        .background(Color("backgroundColor").ignoresSafeArea())
        .navigationTitle(title)
        .refreshable { await model.refresh() }
        .task(id: model.query) { await model.loadIfNeeded() }
    }
}
