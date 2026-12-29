//
//  AddShoppingListView.swift
//  ShoppingManiac2
//
//  Created by Dmitry Matyushkin on 10.10.2021.
//

import SwiftUI

struct AddShoppingListView: View {
    @State private var listName = ""
    @FocusState private var editFocused: Bool
    let model: ShoppingModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack {
                    RoundRectTextField(title: "Shopping list name", input: $listName, focus: $editFocused)
                    if let error = model.saveError {
                        Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                    }
                }
                .padding()
            }
            .keyboardDismissButton(isFocused: editFocused) { editFocused = false }
            .background(Color("backgroundColor").ignoresSafeArea())
            .navigationTitle("New list")
            .editorToolbar(isSaving: model.isSaving, onCancel: {
                editFocused = false
                model.cancelAddingItem()
            }) {
                Button("Create", systemImage: "checkmark") {
                    editFocused = false
                    Task {
                        await model.addItem(name: listName.shoppingNormalizedName)
                    }
                }
            }
        }
    }
}
