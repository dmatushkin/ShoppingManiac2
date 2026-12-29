//
//  ShoppingListItemView.swift
//  ShoppingManiac2
//
//  Created by Dmitry Matyushkin on 27.10.2021.
//

import SwiftUI

struct ShoppingListItemView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let item: ShoppingListItemModel
    let model: ShoppingListViewModel

    var body: some View {
        Button {
            Task {
                await model.togglePurchased(item: item)
            }
        } label: {
            row
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.clear)
        .accessibilityLabel(item.title)
        .accessibilityValue(accessibilityValue)
        .accessibilityHint(item.isPurchased ? "Double tap to mark as not purchased." : "Double tap to mark as purchased.")
        .swipeActions {
            Button("Delete", role: .destructive) {
                Task { await model.removeShoppingListItem(item: item) }
            }
            .tint(Color("cancelColor"))
            Button("Edit") {
                model.itemToShow = item
            }
            .tint(.indigo)
        }
    }

    @ViewBuilder
    private var row: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    checkbox
                    Text(amount)
                        .font(.caption)
                        .foregroundStyle(Color("acceptColor"))
                    importance
                }
                .imageScale(.small)
                title
                if let price { Text(price).font(.caption) }
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                checkbox
                VStack(alignment: .leading, spacing: 4) {
                    title
                    Text([amount, price].compactMap { $0 }.joined(separator: "  ·  "))
                        .font(.subheadline)
                        .foregroundStyle(Color("acceptColor"))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                importance
            }
        }
    }

    private var title: some View {
        Text(item.title)
            .fontWeight(item.isImportant ? .semibold : .regular)
            .strikethrough(item.isPurchased)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var checkbox: some View {
        Image(systemName: item.isPurchased ? "checkmark.circle.fill" : "circle")
            .font(.title3)
            .foregroundStyle(Color("acceptColor"))
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var importance: some View {
        if item.isImportant {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.title3)
                .foregroundStyle(Color("importantItemColor"))
                .accessibilityHidden(true)
        }
    }

    private var amount: String {
        let kind = item.isWeight ? "Weight" : "Quantity"
        return "\(kind) \(ShoppingDecimal.format(item.amount))"
    }

    private var price: String? {
        item.price == 0 ? nil : "Price \(ShoppingDecimal.format(item.price))"
    }

    private var accessibilityValue: String {
        var values = [item.isPurchased ? "Purchased" : "Not purchased"]
        if item.isImportant {
            values.append("Important")
        }
        values.append(amount)
        if let price { values.append(price) }
        return values.joined(separator: ", ")
    }
}
