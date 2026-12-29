//
//  ShoppingListView.swift
//  ShoppingManiac2
//
//  Created by Dmitry Matyushkin on 26.10.2021.
//

import SwiftUI

struct ShoppingListView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var model: ShoppingListViewModel
    @State private var searchText = ""
    @State private var revision = 0
    private let catalog: any CatalogRepository
    private let changes: AppChanges

    init(
        list: ShoppingListModel, repository: any ShoppingListRepository, catalog: any CatalogRepository,
        exporter: any ShoppingListExporting, changes: AppChanges, toasts: ToastCenter
    ) {
        self.catalog = catalog
        self.changes = changes
        _model = State(initialValue: ShoppingListViewModel(
            list: list, repository: repository, exporter: exporter, changes: changes, toasts: toasts
        ))
    }

    var body: some View {
        let displayedOutput = model.output.filtered(by: searchText)
        List {
            ForEach(displayedOutput.sections) { section in
                Section {
                    ShoppingListSectionContent(model: model, section: section)
                } header: {
                    Text(section.title)
                        .font(section.isStore ? .headline : .subheadline)
                        .foregroundStyle(Color("acceptColor"))
                }
                .listRowBackground(Color.clear)
            }
            ForEach(displayedOutput.items) { item in
                ShoppingListItemView(item: item, model: model)
            }
        }
        #if os(iOS)
        .listStyle(.grouped)
        #else
        .listStyle(.inset)
        #endif
        .overlay {
            if let error = model.refreshError {
                LoadErrorView(title: "Unable to refresh this list", reason: error) { revision += 1 }
                    .background(Color("backgroundColor"))
            } else if displayedOutput.isEmpty {
                if searchText.shoppingNormalizedName.isEmpty {
                    ListEmptyState(title: "No items", icon: "cart", actionTitle: "Add first item") {
                        model.showAddSheet = true
                    }
                } else {
                    ContentUnavailableView.search
                }
            }
        }
        .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search")
        .task(id: revision) { await model.reload() }
        .refreshable { await model.reload() }
        .onReceive(changes.publisher(for: .items)) { revision += 1 }
        .navigationTitle(Text(model.list.title))
        .navigationBarTitleDisplayMode(dynamicTypeSize.isAccessibilitySize ? .inline : .automatic)
        .background(Color("backgroundColor").ignoresSafeArea())
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    model.showShareSheet = true
                } label: {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .accessibilityIdentifier("shoppingList.shareButton")
                .confirmationDialog("Share", isPresented: $model.showShareSheet) {
                    Button("Share with file") {
                        Task { await model.shareByFile() }
                    }
                }
            }
            ToolbarItem(placement: Self.addItemPlacement) {
                Button("Add item", systemImage: "plus") {
                    model.showAddSheet = true
                }
                .accessibilityIdentifier("shoppingList.addItemButton")
            }
        }
        .sheet(isPresented: $model.showAddSheet, onDismiss: model.closeEditor) {
            EditShoppingListItemView(model: model, catalog: catalog, item: nil)
        }
        .sheet(item: $model.itemToShow, onDismiss: model.closeEditor) { item in
            EditShoppingListItemView(model: model, catalog: catalog, item: item)
        }
        .sheet(item: $model.dataToShare) { item in
            ShareSheet(file: item)
        }
        .overlay {
            if model.isLoading { LoadingView().opacity(0.9) }
        }
    }

    /// Keep the main shopping action accessible when the toolbar overflows.
    private static var addItemPlacement: ToolbarItemPlacement {
        if #available(iOS 27, *) {
            .topBarPinnedTrailing
        } else {
            .primaryAction
        }
    }
}

private extension ShoppingListOutput {
    var isEmpty: Bool {
        sections.isEmpty && items.isEmpty
    }

    func filtered(by searchText: String) -> ShoppingListOutput {
        let query = searchText.shoppingCanonicalName
        guard !query.isEmpty else { return self }

        return ShoppingListOutput(
            sections: sections.compactMap { $0.filtered(by: query) },
            items: items.filter { $0.matches(query) }
        )
    }
}

private extension ShoppingListSection {
    func filtered(by query: String) -> ShoppingListSection? {
        if title.shoppingCanonicalName.contains(query) {
            return self
        }

        let filteredSubsections = subsections.compactMap { $0.filtered(by: query) }
        let filteredItems = items.filter { $0.matches(query) }
        guard !filteredSubsections.isEmpty || !filteredItems.isEmpty else { return nil }

        return ShoppingListSection(
            id: id,
            title: title,
            isStore: isStore,
            subsections: filteredSubsections,
            items: filteredItems
        )
    }
}

private extension ShoppingListItemModel {
    func matches(_ query: String) -> Bool {
        [title, ShoppingDecimal.format(amount), store, category, ShoppingDecimal.format(price)]
            .contains { $0.shoppingCanonicalName.contains(query) }
    }
}
