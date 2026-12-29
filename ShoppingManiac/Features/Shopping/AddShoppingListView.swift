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
        VStack {
            RoundRectTextField(title: "Shopping list name", input: $listName, focus: $editFocused)
            if let error = model.saveError {
                Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
            }
            HStack {
                LargeButton(title: "Cancel", style: .cancel, action: {
                    editFocused = false
                    model.cancelAddingItem()
                })
                LargeButton(title: "Create", style: .accept, action: {
                    editFocused = false
                    Task {
                        await model.addItem(name: listName.shoppingNormalizedName)
                    }
                })
            }.padding([.top])
        }
        .disabled(model.isSaving)
        .interactiveDismissDisabled(model.isSaving)
        .frame(maxHeight: .infinity, alignment: .top)
        .padding()
        .keyboardDismissButton(isFocused: editFocused) { editFocused = false }
        .background(Color("backgroundColor").ignoresSafeArea())
    }
}
