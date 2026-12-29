import Foundation
import SwiftData

/// An intermediate store with both rating fields available in the same context.
enum RatingMigrationSchema: VersionedSchema {
    static let versionIdentifier = Schema.Version(0, 2, 0)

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

    @Model
    final class ShoppingList {
        var name: String = ""
        var date: Date = Date()
        var isRemoved: Bool = false
        @Relationship(deleteRule: .nullify, inverse: \ShoppingListItem.list) var items: [ShoppingListItem]? = []

        init() {}
    }

    @Model
    final class ShoppingListItem {
        var isImportant: Bool = false
        var isRemoved: Bool = false
        var isWeight: Bool = false
        var price: Decimal = 0
        var purchased: Bool = false
        var quantity: Decimal = 0
        var rating: Int = 0
        var good: Good?
        var list: ShoppingList?
        var store: Store?

        init() {}
    }

    @Model
    final class Good {
        var personalRating: Int = 0
        var name: String = ""
        var canonicalName: String = ""
        var isRemoved: Bool = false
        var category: Category?
        @Relationship(deleteRule: .nullify, inverse: \ShoppingListItem.good) var items: [ShoppingListItem]? = []

        init() {}
    }

    @Model
    final class Category {
        var name: String = ""
        var canonicalName: String = ""
        var isRemoved: Bool = false
        @Relationship(deleteRule: .nullify, inverse: \Good.category) var goods: [Good]? = []
        @Relationship(deleteRule: .cascade, inverse: \CategoryStoreOrder.category) var orders: [CategoryStoreOrder]? = []

        init() {}
    }

    @Model
    final class Store {
        var name: String = ""
        var canonicalName: String = ""
        var isRemoved: Bool = false
        @Relationship(deleteRule: .nullify, inverse: \ShoppingListItem.store) var items: [ShoppingListItem]? = []
        @Relationship(deleteRule: .cascade, inverse: \CategoryStoreOrder.store) var orders: [CategoryStoreOrder]? = []

        init() {}
    }

    @Model
    final class CategoryStoreOrder {
        var order: Int = 0
        var category: Category?
        var store: Store?

        init() {}
    }
}
