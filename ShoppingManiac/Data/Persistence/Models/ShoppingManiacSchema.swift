//
//  ShoppingManiacSchema.swift
//  ShoppingManiac2
//
//  Created by Dmitry Matyushkin on 27.05.2026.
//

import Foundation
import SwiftData

/// The hash modifiers on the three catalog keys make their normalization change a one-time migration.
enum ShoppingManiacSchemaV2: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            ShoppingList.self,
            ShoppingListItem.self,
            Good.self,
            Category.self,
            Store.self,
            CategoryStoreOrder.self
        ]
    }
}

enum ShoppingManiacMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [
            OriginalShoppingSchema.self,
            LegacyShoppingSchema.self,
            RatingMigrationSchema.self,
            ShoppingManiacSchemaV1.self,
            ShoppingManiacSchemaV2.self
        ]
    }

    static var stages: [MigrationStage] {
        [
            .custom(
                fromVersion: OriginalShoppingSchema.self,
                toVersion: LegacyShoppingSchema.self,
                willMigrate: nil,
                didMigrate: restoreDecimalValues
            ),
            .lightweight(fromVersion: LegacyShoppingSchema.self, toVersion: RatingMigrationSchema.self),
            .custom(
                fromVersion: RatingMigrationSchema.self,
                toVersion: ShoppingManiacSchemaV1.self,
                willMigrate: copyItemRatings,
                didMigrate: nil
            ),
            .custom(
                fromVersion: ShoppingManiacSchemaV1.self,
                toVersion: ShoppingManiacSchemaV2.self,
                willMigrate: rebuildCatalogKeys,
                didMigrate: nil
            )
        ]
    }

    /// SwiftData widens the binary Float approximation during migration. Only the original
    /// store needs its shortest round-tripping decimal representation restored.
    private static func restoreDecimalValues(_ context: ModelContext) throws {
        func decimal(_ value: Decimal) -> Decimal {
            let original = NSDecimalNumber(decimal: value).floatValue
            return Decimal(string: String(original), locale: Locale(identifier: "en_US_POSIX")) ?? value
        }

        for item in try context.fetch(FetchDescriptor<LegacyShoppingSchema.ShoppingListItem>()) {
            item.price = decimal(item.price)
            item.quantity = decimal(item.quantity)
        }
        try context.save()
    }

    /// Copy by relationship while both rating fields still exist. Goods may share a name.
    private static func copyItemRatings(_ context: ModelContext) throws {
        for item in try context.fetch(FetchDescriptor<RatingMigrationSchema.ShoppingListItem>()) {
            item.rating = item.good?.personalRating ?? 0
        }
        try context.save()
    }

    /// Each row keeps its original identity and links even when several keys become equal.
    private static func rebuildCatalogKeys(_ context: ModelContext) throws {
        for good in try context.fetch(FetchDescriptor<ShoppingManiacSchemaV1.Good>()) {
            good.canonicalName = good.name.shoppingCanonicalName
        }
        for category in try context.fetch(FetchDescriptor<ShoppingManiacSchemaV1.Category>()) {
            category.canonicalName = category.name.shoppingCanonicalName
        }
        for store in try context.fetch(FetchDescriptor<ShoppingManiacSchemaV1.Store>()) {
            store.canonicalName = store.name.shoppingCanonicalName
        }
        try context.save()
    }
}

enum ShoppingManiacSchema {
    static var current: Schema {
        Schema(versionedSchema: ShoppingManiacSchemaV2.self)
    }
}
