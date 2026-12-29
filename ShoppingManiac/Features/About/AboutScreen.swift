//
//  AboutScreen.swift
//  ShoppingManiac2
//
//  Created by Dmitry Matyushkin on 12.06.2021.
//

import SwiftUI

struct AboutScreen: View {

    @State private var model: AboutModel
    let shortVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Unknown"
    let longVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "Unknown"

    init(exporter: any ShoppingListExporting, toasts: ToastCenter) {
        _model = State(initialValue: AboutModel(exporter: exporter, toasts: toasts))
    }

    var body: some View {
        SinglePane {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text("\(shortVersion) build \(longVersion)").font(.headline)
                    Text("Simple application to organize your shopping lists")
                    VStack(spacing: 12) {
                        LargeButton(title: "Create backup", style: .accept) {
                            Task { await model.makeBackup() }
                        }
                        .disabled(model.isLoading)
                        .accessibilityIdentifier("about.createBackupButton")
                        .overlay {
                            if model.isLoading { ProgressView() }
                        }
                        Text("Backups include shopping lists and their items. They skip the separate catalog, category assignments and store order.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: 560)
                .padding()
            }
        }
        .background(Color("backgroundColor").ignoresSafeArea())
        .navigationTitle("ShoppingManiac")
        .sheet(item: $model.dataToShare) { item in
            ShareSheet(file: item)
        }
    }
}
