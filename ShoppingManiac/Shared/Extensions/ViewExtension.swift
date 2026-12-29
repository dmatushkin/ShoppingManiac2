//
//  ViewExtension.swift
//  ShoppingManiac2
//
//  Created by Dmitry Matyushkin on 23.11.2021.
//

import SwiftUI

extension View {
    /// Keep the control above the keyboard without the invalid frame produced
    /// by SwiftUI's keyboard toolbar on first focus in a sheet.
    func keyboardDismissButton(isFocused: Bool, action: @escaping () -> Void) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            if isFocused {
                Button(action: action) {
                    Label("Dismiss keyboard", systemImage: "keyboard.chevron.compact.down")
                        .labelStyle(.iconOnly)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("keyboard.dismiss")
                .padding(.horizontal)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .background(.bar)
            }
        }
    }

    func northWestShadow(radius: CGFloat = 16, offset: CGFloat = 6) -> some View {
        shadow(color: .highlight, radius: radius, x: -offset, y: -offset)
            .shadow(color: .shadow, radius: radius, x: offset, y: offset)
    }
}
