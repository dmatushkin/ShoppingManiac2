//
//  ShareSheet.swift
//  ShoppingManiac2
//
//  Created by Dmitry Matyushkin on 25.01.2022.
//

import SwiftUI

#if os(iOS)
struct ShareSheet: UIViewControllerRepresentable {
    let file: ExportedList
    
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [file.url], applicationActivities: nil)
        controller.completionWithItemsHandler = { [file] _, _, _, _ in
            // Some activities read the URL after the sheet has disappeared.
            withExtendedLifetime(file) {}
        }
        return controller
    }
    
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {
    }
}
#elseif os(macOS)
import AppKit

struct ShareSheet: NSViewControllerRepresentable {
    let file: ExportedList

    func makeNSViewController(context: Context) -> NSViewController {
        let viewController = NSViewController()
        viewController.view = NSView()

        DispatchQueue.main.async {
            let picker = NSSharingServicePicker(items: [file.url])
            picker.show(relativeTo: .zero, of: viewController.view, preferredEdge: .minY)
        }

        return viewController
    }

    func updateNSViewController(_ nsViewController: NSViewController, context: Context) {
    }
}
#endif
