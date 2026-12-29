import SwiftUI

/// Displays a snapshot of the rows, including the ones targeted by a swipe.
struct ListResultsView<Item: Identifiable & Sendable>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Bindable var model: ListResults<Item>
    let rowTitle: KeyPath<Item, String>
    let title: String
    let emptyState: ListEmptyState
    /// The sidebar itself can be compact even when both columns are visible.
    let isExpanded: Bool

    var body: some View {
        let rows = model.items
        List(selection: $model.selectedID) {
            ForEach(rows) { item in
                NavigationLink(value: item.id) {
                    Text(item[keyPath: rowTitle])
                }
                .listRowBackground(isExpanded ? nil : Color.clear)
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
                if !model.query.search.isEmpty {
                    ContentUnavailableView.search
                } else if !isExpanded {
                    emptyState
                }
            }
        }
        .background(Color("backgroundColor").ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(dynamicTypeSize.isAccessibilitySize ? .inline : .automatic)
        .refreshable { await model.refresh() }
        .task(id: model.query) { await model.loadIfNeeded() }
    }
}

/// Place the first action in the available pane, once per screen.
struct ListEmptyState: View {
    let title: String
    let icon: String
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: icon)
        } actions: {
            Button(actionTitle, systemImage: "plus", action: action)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(Color("acceptColor"))
                .foregroundStyle(Color("buttonTextColor"))
        }
    }
}
