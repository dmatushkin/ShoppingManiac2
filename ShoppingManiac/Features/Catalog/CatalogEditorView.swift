import SwiftUI

/// A draft stays on screen until it is saved or explicitly dismissed.
struct CatalogEditorView: View {
    @Bindable var draft: CatalogEditorModel
    var showsCancelButton = true
    let onClose: () -> Void
    @State private var isAddingMember = false
    @FocusState private var nameFocused: Bool
    @FocusState private var categoryFocused: Bool
    #if os(iOS)
    @State private var editMode: EditMode = .inactive
    #endif

    var body: some View {
        Form {
            Section {
                RoundRectTextField(title: "\(itemType.capitalized) name", input: $draft.name, focus: $nameFocused)
                if case .good = draft.target {
                    RoundRectTextField(title: "Category name", input: $draft.categoryName, focus: $categoryFocused)
                }
                if let error = draft.saveError {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("catalog.saveError")
                }
                if draft.phase == .conflict {
                    Button("Reload", action: draft.requestReload)
                }
            }
            .listRowBackground(Color.clear)
            members
                .listRowBackground(Color.clear)
        }
        #if os(iOS)
        .environment(\.editMode, $editMode)
        #endif
        .scrollContentBackground(.hidden)
        .keyboardDismissButton(isFocused: nameFocused || categoryFocused, action: dismissKeyboard)
        .background(Color("backgroundColor").ignoresSafeArea())
        .navigationTitle(draft.isNew ? "Add \(itemType)" : "Edit \(itemType)")
        .sheet(isPresented: $isAddingMember) {
            if let memberKind {
                CatalogMemberPicker(draft: draft, kind: memberKind)
            }
        }
        .editorToolbar(
            isSaving: draft.phase == .saving || draft.phase == .saved,
            onCancel: showsCancelButton ? onClose : nil
        ) {
            Button(draft.isNew ? "Add" : "Save", systemImage: "checkmark") {
                dismissKeyboard()
                Task {
                    if await draft.save() { onClose() }
                }
            }
            .disabled(!draft.canSave)
            .accessibilityIdentifier("\(itemType)Editor.saveButton")
        }
        .task(id: draft.memberRevision) {
            if draft.phase == .loading { await draft.loadMembers() }
        }
    }

    @ViewBuilder
    private var members: some View {
        switch draft.phase {
        case .loading:
            ProgressView()
        case .failed(let reason):
            Text(reason)
            Button("Retry", action: draft.requestReload)
        case .ready, .saving, .saved, .conflict:
            if let memberKind {
                CatalogMembersView(draft: draft, kind: memberKind) {
                    dismissKeyboard()
                    isAddingMember = true
                }
                .disabled(draft.phase == .conflict)
            }
        }
    }

    private var memberKind: CatalogMembersView.Kind? {
        switch draft.target {
        case .good: nil
        case .category: .goods
        case .store: .categories
        }
    }

    private var itemType: String {
        switch draft.target {
        case .good: "good"
        case .category: "category"
        case .store: "store"
        }
    }

    private func dismissKeyboard() {
        nameFocused = false
        categoryFocused = false
    }
}
