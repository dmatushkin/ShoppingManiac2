//
//  ViewExtension.swift
//  ShoppingManiac2
//
//  Created by Dmitry Matyushkin on 23.11.2021.
//

import SwiftUI

/// Apply visibility after the split view changes columns. Updating it during
/// collapse can leave the new compact toolbar without its native Back button.
struct SplitViewBackButton: ViewModifier {
    let isExpanded: Bool
    @State private var hidesBackButton = false

    func body(content: Content) -> some View {
        content
            .navigationBarBackButtonHidden(hidesBackButton)
            .onChange(of: isExpanded, initial: true) { _, expanded in
                hidesBackButton = expanded
            }
    }
}

extension View {
    /// Keep editor actions reachable when a sheet resizes or its toolbar moves to the side.
    func editorToolbar<Confirmation: View>(
        isSaving: Bool = false,
        onCancel: (() -> Void)?,
        @ViewBuilder confirmation: () -> Confirmation
    ) -> some View {
        navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let onCancel {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", systemImage: "xmark", action: onCancel)
                            .disabled(isSaving)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    confirmation().disabled(isSaving)
                }
            }
            .disabled(isSaving)
            .interactiveDismissDisabled(isSaving)
    }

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
