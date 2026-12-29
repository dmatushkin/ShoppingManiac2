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

        var labelColor: Color {
            switch self {
            case .accept: Color("buttonTextColor")
            case .cancel: .white
            }
        }
    }

    let title: LocalizedStringKey
    let style: Style
    var isLoading = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                if isLoading {
                    ProgressView()
                        .tint(style.labelColor)
                }
                Text(title)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .foregroundStyle(style.labelColor)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .tint(style.color)
        .disabled(isLoading)
    }
}

#Preview {
    VStack {
        LargeButton(title: "Create backup", style: .accept, action: {})
        LargeButton(title: "Create backup", style: .accept, isLoading: true, action: {})
        LargeButton(title: "Cancel", style: .cancel, action: {})
    }
    .padding()
}
