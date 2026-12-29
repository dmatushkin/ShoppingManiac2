//
//  ShoppingListItemView.swift
//  ShoppingManiac2
//
//  Created by Dmitry Matyushkin on 27.10.2021.
//

import SwiftUI

struct ShoppingListItemView: View {
    let item: ShoppingListItemModel
    let model: ShoppingListViewModel

    var body: some View {
        Button {
            Task {
                await model.togglePurchased(item: item)
            }
        } label: {
            HStack {
                Image(systemName: item.isPurchased ? "checkmark.square" : "square")
                    .padding([.top, .bottom], 8)
                    .accessibilityHidden(true)
                Text(item.title).padding([.top, .bottom], 8)
                if item.isImportant {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(.orange)
                        .accessibilityHidden(true)
                }
                Spacer()
                Text(ShoppingDecimal.format(item.amount))
            }.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(item.isImportant ? Color("importantItemColor") : Color("backgroundColor"))
        .accessibilityLabel(item.title)
        .accessibilityValue(accessibilityValue)
        .accessibilityHint(item.isPurchased ? "Double tap to mark as not purchased." : "Double tap to mark as purchased.")
        .swipeActions {
                Button("Delete") {
                    Task {
                        await model.removeShoppingListItem(item: item)
                    }
                }.tint(.red)
                Button("Edit") {
                    model.itemToShow = item
                }
        }
    }

    private var accessibilityValue: String {
        var values = [item.isPurchased ? "Purchased" : "Not purchased"]
        if item.isImportant {
            values.append("Important")
        }
        values.append("Amount \(ShoppingDecimal.format(item.amount))")
        return values.joined(separator: ", ")
    }
}
