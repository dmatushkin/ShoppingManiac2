import SwiftUI

/// The shared search, navigation and deletion controls for catalog tabs.
struct CatalogListView<Item: CatalogItem>: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State var model: ListResults<Item>
    let title: String
    let icon: String
    let addTitle: String
    let addIdentifier: String
    let makeDraft: (Item?) -> CatalogEditorModel

    @State private var draft: CatalogEditorModel?
    @State private var newDraft: CatalogEditorModel?

    private var isEditing: Bool {
        draft?.hasUnsavedChanges == true || draft?.phase == .saving
    }

    var body: some View {
        let isExpanded = horizontalSizeClass == .regular
        let emptyState = ListEmptyState(
            title: "No \(title.lowercased())", icon: icon, actionTitle: addTitle, action: startAdding
        )
        NavigationSplitView {
            ListResultsView(
                model: model, rowTitle: \.name, title: title,
                emptyState: emptyState, isExpanded: isExpanded
            )
            .searchable(text: $model.query.search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(addTitle, systemImage: "plus", action: startAdding)
                        .accessibilityIdentifier(addIdentifier)
                }
            }
            .disabled(isEditing)
        } detail: {
            if let draft {
                CatalogEditorView(draft: draft, showsCancelButton: isExpanded) {
                    model.selection = nil
                }
                .modifier(SplitViewBackButton(isExpanded: isExpanded))
                .id(draft.id)
            } else if model.items.isEmpty {
                Color("backgroundColor").ignoresSafeArea()
                    .overlay {
                        if isExpanded && model.query.search.isEmpty && model.loadError == nil { emptyState }
                    }
            } else {
                ContentUnavailableView("Select an item to edit", systemImage: icon)
                    .background(Color("backgroundColor").ignoresSafeArea())
            }
        }
        .navigationSplitViewStyle(.balanced)
        .onChange(of: model.selection) { previous, selection in
            guard previous?.id != selection?.id || (!isEditing && draft?.phase != .conflict) else { return }
            draft = selection.map { makeDraft($0) }
        }
        .sheet(item: $newDraft) { draft in
            NavigationStack {
                CatalogEditorView(draft: draft) { newDraft = nil }
            }
        }
    }

    private func startAdding() {
        newDraft = makeDraft(nil)
    }
}
