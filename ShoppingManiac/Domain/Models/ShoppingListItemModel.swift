//
//  ShoppingListItemModel.swift
//  ShoppingManiac2
//
//  Created by Dmitry Matyushkin on 10.10.2021.
//

import Foundation

nonisolated struct ShoppingListItemModel: Identifiable, Sendable {
    let id: String
    let title: String
    let store: String
    let category: String
    let categoryStoreOrder: Int?
    let isPurchased: Bool
    let amount: Decimal
    let isWeight: Bool
    let price: Decimal
    let isImportant: Bool
    let rating: Int
    let goodID: String?
    let storeID: String?

    init(
        id: String,
        title: String,
        store: String,
        category: String,
        categoryStoreOrder: Int?,
        isPurchased: Bool,
        amount: Decimal,
        isWeight: Bool,
        price: Decimal,
        isImportant: Bool,
        rating: Int,
        goodID: String? = nil,
        storeID: String? = nil
    ) {
        self.id = id
        self.title = title
        self.store = store
        self.category = category
        self.categoryStoreOrder = categoryStoreOrder
        self.isPurchased = isPurchased
        self.amount = amount
        self.isWeight = isWeight
        self.price = price
        self.isImportant = isImportant
        self.rating = rating
        self.goodID = goodID
        self.storeID = storeID
    }
}
