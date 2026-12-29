import SwiftUI

/// A category's goods or a store's ordered categories.
struct CatalogMembersView: View {
    enum Kind {
        case goods
        case categories
    }

    let draft: CatalogEditorModel
    let kind: Kind
    let onAdd: () -> Void
    #if os(iOS)
    @Environment(\.editMode) private var editMode
    #endif

    var body: some View {
        Section {
            HStack {
                Text(kind == .goods ? "Goods" : "Categories")
                    .frame(maxWidth: .infinity, alignment: .leading)
                #if os(iOS)
                if kind == .categories, let editMode, draft.members.count > 1 || editMode.wrappedValue.isEditing {
                    let isEditing = editMode.wrappedValue.isEditing
                    Button(isEditing ? "Done" : "Reorder", systemImage: isEditing ? "checkmark" : "arrow.up.arrow.down") {
                        editMode.wrappedValue = isEditing ? .inactive : .active
                    }
                }
                #endif
                Button(kind == .goods ? "Add good" : "Add category", systemImage: "plus", action: onAdd)
                    .accessibilityIdentifier(kind == .goods ? "categoryEditor.addGoodButton" : "storeEditor.addCategoryButton")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.bordered)
            .controlSize(.large)
            if kind == .categories {
                rows.onMove(perform: moveCategories)
            } else {
                rows
            }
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
struct CatalogMemberPicker: View {
    let draft: CatalogEditorModel
    let kind: CatalogMembersView.Kind
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var picked: CatalogSelection?
    @State private var suggestions: [CatalogSelection] = []
    @State private var error: String?
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    RoundRectTextField(title: kind == .goods ? "Good name" : "Category name", input: $name, focus: $focused)
                        .onChange(of: name) {
                            if picked?.name != name { picked = nil }
                        }
                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle")
                    }
                    if focused && picked == nil {
                        ForEach(suggestions) { suggestion in
                            Button(suggestion.name) {
                                picked = suggestion
                                name = suggestion.name
                                focused = false
                            }
                            .accessibilityIdentifier("catalog.suggestion.\(suggestion.id)")
                        }
                    }
                }
                .listRowBackground(Color.clear)
            }
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.never)
            .keyboardDismissButton(isFocused: focused) { focused = false }
            .background(Color("backgroundColor").ignoresSafeArea())
            .navigationTitle(kind == .goods ? "Add good" : "Add category")
            .editorToolbar(onCancel: { dismiss() }) {
                Button("Add", systemImage: "checkmark") {
                    let selection = picked ?? CatalogSelection(name: name.shoppingNormalizedName)
                    draft.addMember(selection)
                    dismiss()
                }
                .disabled(name.shoppingNormalizedName.isEmpty)
                .accessibilityIdentifier(kind == .goods ? "addGoodToCategory.saveButton" : "addCategoryToStore.saveButton")
            }
        }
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
