//
//  LargeButton.swift
//  ShoppingManiac2
//
//  Created by Dmitry Matyushkin on 29.10.2021.
//

import SwiftUI

struct LargeButton: View {

    enum Style {
        case accept, cancel

        var color: Color {
            switch self {
            case .accept: Color("acceptColor")
            case .cancel: Color("cancelColor")
            }
        }
    }

    @Environment(\.isEnabled) private var isEnabled
    let title: String
    let style: Style
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Capsule().fill(style.color))
                .foregroundStyle(isEnabled ? .white : .black.opacity(0.6))
                .northWestShadow()
                .opacity(isEnabled ? 1 : 0.45)
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    Group {
        LargeButton(title: "Save", style: .accept, action: {})
            .padding()
            .frame(width: 375, height: 50)
        LargeButton(title: "Cancel", style: .cancel, action: {})
            .padding()
            .frame(width: 375, height: 50)
        HStack {
            LargeButton(title: "Cancel", style: .cancel, action: {})
            LargeButton(title: "Save", style: .accept, action: {})
        }.padding().frame(width: 375, height: 50)
    }
}
