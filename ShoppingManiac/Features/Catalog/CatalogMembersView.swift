import SwiftUI

/// A category's goods or a store's ordered categories.
struct CatalogMembersView: View {
    enum Kind {
        case goods
        case categories
    }

    let draft: CatalogEditorModel
    let kind: Kind
    @State private var isAdding = false
    #if os(iOS)
    @State private var editMode: EditMode = .inactive
    #endif

    var body: some View {
        HStack {
            Text(kind == .goods ? "Goods" : "Categories")
            Spacer()
            #if os(iOS)
            if kind == .categories && (draft.members.count > 1 || editMode.isEditing) {
                Button(editMode.isEditing ? "Done" : "Reorder") {
                    editMode = editMode.isEditing ? .inactive : .active
                }
            }
            #endif
            Button("Add") { isAdding = true }
                .accessibilityIdentifier(kind == .goods ? "categoryEditor.addGoodButton" : "storeEditor.addCategoryButton")
        }
        List {
            if kind == .categories {
                rows.onMove(perform: moveCategories)
            } else {
                rows
            }
        }
        .listStyle(.plain)
        #if os(iOS)
        .environment(\.editMode, $editMode)
        #endif
        .sheet(isPresented: $isAdding) {
            CatalogMemberPicker(draft: draft, kind: kind)
        }
    }

    private var rows: some DynamicViewContent {
        ForEach(draft.members) { member in
            Text(member.name)
        }
        .onDelete { draft.members.remove(atOffsets: $0) }
    }

    private func moveCategories(from offsets: IndexSet, to destination: Int) {
        draft.members.move(fromOffsets: offsets, toOffset: destination)
    }
}

/// Search results retain their IDs until the user edits the selected name.
private struct CatalogMemberPicker: View {
    let draft: CatalogEditorModel
    let kind: CatalogMembersView.Kind
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var picked: CatalogSelection?
    @State private var suggestions: [CatalogSelection] = []
    @State private var error: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack {
            RoundRectTextField(title: kind == .goods ? "Good name" : "Category name", input: $name, focus: $focused)
                .onChange(of: name) {
                    if picked?.name != name { picked = nil }
                }
            HStack {
                LargeButton(title: "Cancel", style: .cancel) { dismiss() }
                LargeButton(title: "Add", style: .accept) {
                    let selection = picked ?? CatalogSelection(name: name.shoppingNormalizedName)
                    draft.addMember(selection)
                    dismiss()
                }
                .disabled(name.shoppingNormalizedName.isEmpty)
                .accessibilityIdentifier(kind == .goods ? "addGoodToCategory.saveButton" : "addCategoryToStore.saveButton")
            }
            .padding(.top)
            if let error {
                Label(error, systemImage: "exclamationmark.triangle")
            }
            if focused && picked == nil {
                List(suggestions) { suggestion in
                    Button(suggestion.name) {
                        picked = suggestion
                        name = suggestion.name
                        focused = false
                    }
                    .accessibilityIdentifier("catalog.suggestion.\(suggestion.id)")
                }
                .listStyle(.plain)
            }
            Spacer()
        }
        .padding()
        .keyboardDismissButton(isFocused: focused) { focused = false }
        .background(Color("backgroundColor").ignoresSafeArea())
        .task(id: name) { await search(name) }
    }

    private func search(_ text: String) async {
        suggestions = []
        error = nil
        guard picked == nil, !text.shoppingNormalizedName.isEmpty else { return }
        do {
            try await Task.sleep(for: .milliseconds(250))
            let results = try await draft.suggestions(for: text)
            try Task.checkCancellation()
            suggestions = results
        } catch {
            guard !Task.isCancelled else { return }
            self.error = error.localizedDescription
        }
    }
}
