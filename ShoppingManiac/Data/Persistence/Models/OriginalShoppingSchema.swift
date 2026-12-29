import Foundation
import SwiftData

/// The original SwiftData store with Float amounts and no catalog keys.
enum OriginalShoppingSchema: VersionedSchema {
    static let versionIdentifier = Schema.Version(0, 0, 1)

    static var models: [any PersistentModel.Type] {
        [
            ShoppingList.self,
            ShoppingListItem.self,
            Good.self,
            Category.self,
            Store.self,
            CategoryStoreOrder.self,
            GoodRating.self,
            Picture.self
        ]
    }

    @Model
    final class ShoppingList {
        var uniqueId: String = ""
        var name: String = ""
        var date: Date = Date()
        var isRemoved: Bool = false
        var ownerName: String?
        @Relationship(deleteRule: .nullify, inverse: \ShoppingListItem.list) var items: [ShoppingListItem]? = []

        init() {}
    }

    @Model
    final class ShoppingListItem {
        var uniqueId: String = ""
        var comment: String?
        var isImportant: Bool = false
        var isRemoved: Bool = false
        var isWeight: Bool = false
        var price: Float = 0
        var purchased: Bool = false
        var purchaseDate: Date?
        var quantity: Float = 0
        var good: Good?
        var list: ShoppingList?
        var store: Store?

        init() {}
    }

    @Model
    final class Good {
        var name: String = ""
        var personalRating: Int = 0
        var category: Category?
        @Relationship(deleteRule: .nullify, inverse: \ShoppingListItem.good) var items: [ShoppingListItem]? = []
        @Relationship(deleteRule: .cascade, inverse: \GoodRating.good) var ratings: [GoodRating]? = []
        @Relationship(deleteRule: .cascade, inverse: \Picture.good) var pictures: [Picture]? = []

        init() {}
    }

    @Model
    final class Category {
        var name: String = ""
        var parent: Category?
        @Relationship(deleteRule: .nullify, inverse: \Category.parent) var children: [Category]? = []
        @Relationship(deleteRule: .nullify, inverse: \Good.category) var goods: [Good]? = []
        @Relationship(deleteRule: .cascade, inverse: \CategoryStoreOrder.category) var orders: [CategoryStoreOrder]? = []

        init() {}
    }

    @Model
    final class Store {
        var name: String = ""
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

    @Model
    final class GoodRating {
        var date: Date?
        var rating: Int = 0
        var good: Good?

        init() {}
    }

    @Model
    final class Picture {
        @Attribute(.externalStorage) var image: Data?
        var shotDate: Date?
        var good: Good?

        init() {}
    }
}
