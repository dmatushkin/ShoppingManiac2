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
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Simple application to organize your shopping lists")
                        Text("Version \(shortVersion) (build \(longVersion))")
                            .font(.subheadline)
                    }
                    Divider()
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Backups")
                            .font(.title2.bold())
                            .accessibilityAddTraits(.isHeader)
                        Text("Backups include shopping lists and their items. They skip the separate catalog, category assignments and store order.")
                            .font(.callout)
                        LargeButton(title: "Create backup", style: .accept, isLoading: model.isLoading) {
                            Task { await model.makeBackup() }
                        }
                        .accessibilityIdentifier("about.createBackupButton")
                        .padding(.top, 4)
                    }
                }
                .frame(maxWidth: 560, alignment: .leading)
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
