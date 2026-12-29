//
//  RoundRectTextField.swift
//  ShoppingManiac2
//
//  Created by Dmitry Matyushkin on 02.11.2021.
//

import SwiftUI

struct RoundRectTextField: View {
    let title: String
    @Binding var input: String
    let focus: FocusState<Bool>.Binding
    @ScaledMetric(relativeTo: .body) private var minimumHeight: CGFloat = 56

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let isFocused = focus.wrappedValue
        let label = Text(title).foregroundStyle(Color.primary.opacity(0.68))

        VStack(alignment: .leading, spacing: 2) {
            if !input.isEmpty {
                label
                    .font(.caption.weight(.medium))
                    .accessibilityHidden(true)
            }
            TextField(title, text: $input, prompt: label)
                .focused(focus)
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .accessibilityIdentifier(title)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: minimumHeight)
        .background(.primary.opacity(0.06), in: shape)
        .overlay {
            shape.strokeBorder(
                isFocused ? Color.accentColor : .primary.opacity(0.15),
                lineWidth: isFocused ? 2 : 1
            )
            .allowsHitTesting(false)
        }
        .contentShape(shape)
        .onTapGesture { focus.wrappedValue = true }
        .listRowSeparator(.hidden)
    }
}
