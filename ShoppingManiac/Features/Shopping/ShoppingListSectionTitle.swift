//
//  ShoppingListSectionTitle.swift
//  ShoppingManiac2
//
//  Created by Dmitry Matyushkin on 26.10.2021.
//

import SwiftUI

struct ShoppingListSectionTitle: View {
    let title: String
    
    var body: some View {
        Text(title.uppercased())
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color("acceptColor"))
            .accessibilityAddTraits(.isHeader)
    }
}
