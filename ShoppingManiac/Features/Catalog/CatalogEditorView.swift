import SwiftUI

/// A draft stays on screen until it is saved or explicitly dismissed.
struct CatalogEditorView: View {
    @State private var draft: CatalogEditorModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool
    @FocusState private var categoryFocused: Bool

    init(target: CatalogEditorModel.Target, repository: any CatalogRepository, changes: AppChanges) {
        _draft = State(initialValue: CatalogEditorModel(target: target, repository: repository, changes: changes))
    }

    var body: some View {
        VStack {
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
            HStack {
                LargeButton(title: "Cancel", style: .cancel) { dismiss() }
                LargeButton(title: draft.isNew ? "Add" : "Save", style: .accept) {
                    dismissKeyboard()
                    Task {
                        if await draft.save() { dismiss() }
                    }
                }
                .disabled(!draft.canSave)
                .accessibilityIdentifier("\(itemType)Editor.saveButton")
            }
            .padding(.top)
            members
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .disabled(draft.phase == .saving || draft.phase == .saved)
        .interactiveDismissDisabled(draft.phase == .saving)
        .padding()
        .keyboardDismissButton(isFocused: nameFocused || categoryFocused, action: dismissKeyboard)
        .background(Color("backgroundColor").ignoresSafeArea())
        .navigationTitle("Edit \(itemType)")
        .task(id: draft.phase) {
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
            switch draft.target {
            case .good:
                EmptyView()
            case .category:
                CatalogMembersView(draft: draft, kind: .goods)
                    .disabled(draft.phase == .conflict)
            case .store:
                CatalogMembersView(draft: draft, kind: .categories)
                    .disabled(draft.phase == .conflict)
            }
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
