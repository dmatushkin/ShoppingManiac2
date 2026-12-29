//
//  ShoppingListModel.swift
//  ShoppingManiac2
//
//  Created by Dmitry Matyushkin on 10.10.2021.
//

import Foundation

nonisolated struct ShoppingListModel: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let date: Date
}
