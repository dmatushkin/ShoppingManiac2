//
//  EditShoppingListItemView.swift
//  ShoppingManiac2
//
//  Created by Dmitry Matyushkin on 27.10.2021.
//

import SwiftUI

struct EditShoppingListItemView: View {
    @State private var dataModel: EditShoppingListItemViewModel
    @FocusState private var itemNameFocused: Bool
    @FocusState private var storeNameFocused: Bool
    @FocusState private var amountFocused: Bool
    @FocusState private var priceFocused: Bool
    let model: ShoppingListViewModel
    let item: ShoppingListItemModel?

    init(model: ShoppingListViewModel, catalog: any CatalogRepository, item: ShoppingListItemModel?) {
        _dataModel = State(initialValue: EditShoppingListItemViewModel(item: item, catalog: catalog))
        self.model = model
        self.item = item
    }

    var body: some View {
        ScrollView {
            VStack {
                RoundRectTextField(title: "Item name", input: $dataModel.itemName, focus: $itemNameFocused)
                if itemNameFocused {
                    AutocompletionList(
                        query: dataModel.itemName,
                        selectedID: dataModel.selectedGoodID ?? item?.goodID,
                        search: dataModel.suggestedGoods,
                        detail: \.category
                    ) { good in
                        dataModel.selectGood(good)
                        itemNameFocused = false
                    }
                }
                RoundRectTextField(title: "Store name", input: $dataModel.storeName, focus: $storeNameFocused)
                if storeNameFocused {
                    AutocompletionList(
                        query: dataModel.storeName,
                        selectedID: dataModel.selectedStoreID ?? item?.storeID,
                        search: dataModel.suggestedStores
                    ) { store in
                        dataModel.selectStore(store)
                        storeNameFocused = false
                    }
                }
                HStack(alignment: .bottom) {
                    RoundRectTextField(title: "Amount", input: $dataModel.amount, focus: $amountFocused)
                        .decimalKeyboard()
                    Picker("Unit", selection: $dataModel.isWeight) {
                        Text("Quantity").tag(false)
                        Text("Weight").tag(true)
                    }.pickerStyle(.menu).padding([.bottom], 2)
                }
                HStack(alignment: .bottom) {
                    RoundRectTextField(title: "Price", input: $dataModel.price, focus: $priceFocused)
                        .decimalKeyboard()
                    RatingView(rating: $dataModel.rating).padding([.bottom], 1)
                }
                Toggle("Is important", isOn: $dataModel.isImportant)
                if let error = dataModel.validationError ?? model.saveError {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                }
                HStack {
                    LargeButton(title: "Cancel", style: .cancel) {
                        dismissKeyboard()
                        model.closeEditor()
                    }
                    LargeButton(title: item == nil ? "Add" : "Save", style: .accept) {
                        guard let details = dataModel.validatedDetails() else { return }
                        dismissKeyboard()
                        Task { await model.save(details, editing: item) }
                    }
                    .disabled(dataModel.itemName.shoppingNormalizedName.isEmpty)
                }
            }
            .padding()
        }
        .scrollDismissesKeyboard(.never)
        .keyboardDismissButton(
            isFocused: itemNameFocused || storeNameFocused || amountFocused || priceFocused,
            action: dismissKeyboard
        )
        .background(Color("backgroundColor").ignoresSafeArea())
        .disabled(model.isSaving)
        .interactiveDismissDisabled(model.isSaving)
    }
}

private extension View {
    @ViewBuilder
    func decimalKeyboard() -> some View {
        #if os(iOS)
        keyboardType(.decimalPad)
        #else
        self
        #endif
    }
}

private extension EditShoppingListItemView {
    func dismissKeyboard() {
        itemNameFocused = false
        storeNameFocused = false
        amountFocused = false
        priceFocused = false
    }
}
