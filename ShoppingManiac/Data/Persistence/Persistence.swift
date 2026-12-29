//
//  Persistence.swift
//  Shared
//
//  Created by Dmitry Matyushkin on 12.06.2021.
//

import Foundation
import SwiftData

@MainActor
final class PersistenceController {
    let container: ModelContainer

    /// Opens the app's persistent store, or an explicitly requested temporary store.
    /// Throws if the store cannot be opened or upgraded.
    convenience init(inMemory: Bool = false) throws {
        let configuration: ModelConfiguration
        if inMemory {
            configuration = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        } else {
            let storeURL = URL.documentsDirectory.appending(path: "ShoppingManiac.sqlite")
            configuration = ModelConfiguration(url: storeURL, cloudKitDatabase: .automatic)
        }
        try self.init(configuration: configuration)
    }

    /// Opens a store using the same migration plan for every configuration.
    init(configuration: ModelConfiguration) throws {
        container = try ModelContainer(
            for: ShoppingManiacSchema.current,
            migrationPlan: ShoppingManiacMigrationPlan.self,
            configurations: [configuration]
        )
    }
}
