//
//  StarItemView.swift
//  ShoppingManiac2
//
//  Created by Dmitry Matyushkin on 29.10.2021.
//

import SwiftUI

struct StarItemView: View {
    
    let ratingValue: Int
    @Binding var rating: Int
    
    var body: some View {
        Button {
            rating = ratingValue
        } label: {
            Image(decorative: rating > (ratingValue - 1) ? "star_selected" : "star_not_selected")
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Rate \(ratingValue) \(ratingValue == 1 ? "star" : "stars")")
        .accessibilityValue(rating >= ratingValue ? "Selected" : "Not selected")
        .accessibilityIdentifier("rating.star.\(ratingValue)")
    }
}
