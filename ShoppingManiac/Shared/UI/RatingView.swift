//
//  RatingView.swift
//  ShoppingManiac2
//
//  Created by Dmitry Matyushkin on 29.10.2021.
//

import SwiftUI

struct RatingView: View {

    @Binding var rating: Int

    var body: some View {
        HStack(spacing: 0) {
            ForEach(1...5, id: \.self) { value in
                StarItemView(ratingValue: value, rating: $rating)
            }
        }
        .padding(4)
        .background(Color("ratingBackgroundColor"), in: .rect(cornerRadius: 10))
    }
}
