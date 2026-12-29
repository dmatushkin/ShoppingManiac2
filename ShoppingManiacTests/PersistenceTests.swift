import Foundation
import SwiftData
import Testing
@testable import ShoppingManiac

@MainActor
struct PersistenceTests {
    @Test("The original Float store upgrades directly with its catalog relationships and item values")
    func upgradeOriginalStore() throws {
        try withStoreURL { url in
            try writeOriginalStore(at: url)
            let configuration = ModelConfiguration(url: url, cloudKitDatabase: .none)
            for _ in 0..<2 {
                let controller = try PersistenceController(configuration: configuration)
                let context = ModelContext(controller.container)
                let items = try context.fetch(FetchDescriptor<ShoppingListItem>())
                #expect(items.count == 2)
                #expect(items.allSatisfy { $0.rating == 4 && $0.good?.name == "Téa" })
                let item = try #require(items.first { !$0.isRemoved })
                #expect(item.list?.name == "Weekly")
                #expect(item.list?.items?.count == 2)
                #expect(item.price == 5.99)
                #expect(item.quantity == 0.1)
                #expect(item.isWeight && item.isImportant && item.purchased)
                #expect(item.good?.canonicalName == "tea")
                #expect(item.good?.category?.canonicalName == "drinks")
                #expect(item.store?.canonicalName == "market")
                let order = try #require(item.store?.orders?.first)
                #expect(order.order == 3)
                #expect(order.category?.persistentModelID == item.good?.category?.persistentModelID)
            }
        }
    }

    @Test("Upgrading an unversioned store copies each good's rating to its own items")
    func upgradeUnversionedStore() throws {
        try withStoreURL { url in
            let price = try #require(Decimal(string: "12.345678901"))
            try writeUnversionedStore(at: url, price: price)
            let controller = try PersistenceController(configuration: ModelConfiguration(url: url, cloudKitDatabase: .none))
            let context = ModelContext(controller.container)
            let items = try context.fetch(FetchDescriptor<ShoppingListItem>())

            #expect(items.count == 3)
            #expect(items.filter { $0.list?.name == "First" }.map(\.rating) == [4])
            #expect(items.filter { $0.list?.name == "Second" }.map(\.rating).sorted() == [1, 4])
            #expect(Set(items.compactMap { $0.good?.persistentModelID }).count == 2)
            #expect(items.allSatisfy { $0.good?.name == "Milk" && $0.good?.isRemoved == false })
            #expect(items.allSatisfy { $0.good?.canonicalName == "milk" })
            #expect(items.allSatisfy { $0.price == price })
            #expect(items.allSatisfy { $0.store?.canonicalName == "market" })
            #expect(items.allSatisfy { $0.good?.category?.canonicalName == "dairy" })
            let order = try #require(try context.fetch(FetchDescriptor<CategoryStoreOrder>()).first)
            #expect(order.order == 7)
            #expect(items.allSatisfy { $0.store?.persistentModelID == order.store?.persistentModelID })
            #expect(items.allSatisfy { $0.good?.category?.persistentModelID == order.category?.persistentModelID })
        }
    }

    @Test("Resuming at the rating migration preserves retired catalog links and items awaiting a good")
    func resumeRatingMigration() throws {
        try withStoreURL { url in
            let configuration = ModelConfiguration(url: url, cloudKitDatabase: .none)
            do {
                let schema = Schema(versionedSchema: RatingMigrationSchema.self)
                let container = try ModelContainer(for: schema, configurations: [configuration])
                let context = ModelContext(container)
                let list = RatingMigrationSchema.ShoppingList()
                let category = RatingMigrationSchema.Category()
                let store = RatingMigrationSchema.Store()
                let order = RatingMigrationSchema.CategoryStoreOrder()
                let good = RatingMigrationSchema.Good()
                context.insert(list)
                context.insert(category)
                context.insert(store)
                context.insert(order)
                context.insert(good)
                list.name = "Friday"
                category.name = "Bäkery"
                store.name = "Outlet"
                order.category = category
                order.store = store
                order.order = 2
                good.name = "Bread"
                good.personalRating = 5
                good.isRemoved = true
                good.category = category
                for link: RatingMigrationSchema.Good? in [good, nil] {
                    let item = RatingMigrationSchema.ShoppingListItem()
                    context.insert(item)
                    item.list = list
                    item.store = store
                    item.good = link
                }
                try context.save()
            }

            let controller = try PersistenceController(configuration: configuration)
            let context = ModelContext(controller.container)
            let list = try #require(try context.fetch(FetchDescriptor<ShoppingList>()).first)
            let items = try #require(list.items)
            #expect(list.name == "Friday")
            #expect(items.count == 2)
            #expect(items.filter { $0.good == nil }.map(\.rating) == [0])
            let linked = try #require(items.first { $0.good != nil })
            #expect(linked.rating == 5)
            #expect(linked.good?.isRemoved == true)
            #expect(linked.good?.category?.canonicalName == "bakery")
            let order = try #require(linked.store?.orders?.first)
            #expect(order.order == 2)
            #expect(order.category?.persistentModelID == linked.good?.category?.persistentModelID)
        }
    }

    @Test("Upgrading V1 preserves separate item ratings and decimal precision")
    func upgradeV1Store() throws {
        try withStoreURL { url in
            let configuration = ModelConfiguration(url: url, cloudKitDatabase: .none)
            let quantity = try #require(Decimal(string: "1.2345678901"))
            do {
                let schema = Schema(versionedSchema: ShoppingManiacSchemaV1.self)
                let container = try ModelContainer(for: schema, configurations: [configuration])
                let context = ModelContext(container)
                let list = ShoppingManiacSchemaV1.ShoppingList()
                list.name = "Weekly"
                let good = ShoppingManiacSchemaV1.Good()
                good.name = "Milk"
                context.insert(list)
                context.insert(good)
                for rating in [2, 5] {
                    let item = ShoppingManiacSchemaV1.ShoppingListItem()
                    context.insert(item)
                    item.list = list
                    item.good = good
                    item.rating = rating
                    item.quantity = quantity
                }
                try context.save()
            }

            let controller = try PersistenceController(configuration: configuration)
            let context = ModelContext(controller.container)
            let items = try context.fetch(FetchDescriptor<ShoppingListItem>())
            #expect(items.map(\.rating).sorted() == [2, 5])
            #expect(items.allSatisfy { $0.list?.name == "Weekly" && $0.good?.name == "Milk" })
            #expect(items.allSatisfy { $0.quantity == quantity })
            #expect(items.allSatisfy { $0.good?.canonicalName == "milk" })
        }
    }

    @Test("Rebuilding stale and blank V1 keys keeps distinct same-key goods, categories and stores")
    func canonicalKeyCollisions() throws {
        try withStoreURL { url in
            let configuration = ModelConfiguration(url: url, cloudKitDatabase: .none)
            do {
                let schema = Schema(versionedSchema: ShoppingManiacSchemaV1.self)
                let container = try ModelContainer(for: schema, configurations: [configuration])
                let context = ModelContext(container)
                for (name, key) in [(" ICE ", "ıce"), ("íce", "")] {
                    let good = ShoppingManiacSchemaV1.Good()
                    let category = ShoppingManiacSchemaV1.Category()
                    let store = ShoppingManiacSchemaV1.Store()
                    let order = ShoppingManiacSchemaV1.CategoryStoreOrder()
                    let item = ShoppingManiacSchemaV1.ShoppingListItem()
                    context.insert(good)
                    context.insert(category)
                    context.insert(store)
                    context.insert(order)
                    context.insert(item)
                    good.name = name
                    good.canonicalName = key
                    category.name = name
                    category.canonicalName = key
                    store.name = name
                    store.canonicalName = key
                    order.store = store
                    order.category = category
                    good.category = category
                    item.good = good
                    item.store = store
                }
                try context.save()
            }

            let controller = try PersistenceController(configuration: configuration)
            let context = ModelContext(controller.container)
            let items = try context.fetch(FetchDescriptor<ShoppingListItem>())
            #expect(items.count == 2)
            #expect(Set(items.compactMap { $0.good?.name }) == [" ICE ", "íce"])
            for item in items {
                let good = try #require(item.good)
                #expect(good.canonicalName == "ice")
                #expect(good.category?.name == good.name)
                #expect(good.category?.canonicalName == "ice")
                #expect(item.store?.name == good.name)
                #expect(item.store?.canonicalName == "ice")
                #expect(item.store?.orders?.first?.category?.persistentModelID == good.category?.persistentModelID)
            }
        }
    }

    @Test("An unreadable store surfaces the error and leaves the original file intact")
    func invalidStore() throws {
        try withStoreURL { url in
            let original = Data("invalid store".utf8)
            try original.write(to: url)
            let configuration = ModelConfiguration(url: url, cloudKitDatabase: .none)
            #expect(throws: SwiftDataError.self) {
                try PersistenceController(configuration: configuration)
            }
            #expect(try Data(contentsOf: url) == original)
        }
    }

    private func writeOriginalStore(at url: URL) throws {
        let schema = Schema(OriginalShoppingSchema.models)
        let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let context = ModelContext(container)
        let list = OriginalShoppingSchema.ShoppingList()
        list.uniqueId = "weekly"
        list.name = "Weekly"
        let good = OriginalShoppingSchema.Good()
        good.name = "Téa"
        good.personalRating = 4
        let category = OriginalShoppingSchema.Category()
        category.name = "Drinks"
        let store = OriginalShoppingSchema.Store()
        store.name = "Market"
        let order = OriginalShoppingSchema.CategoryStoreOrder()
        context.insert(list)
        context.insert(good)
        context.insert(category)
        context.insert(store)
        context.insert(order)
        let rating = OriginalShoppingSchema.GoodRating()
        let picture = OriginalShoppingSchema.Picture()
        context.insert(rating)
        context.insert(picture)
        rating.rating = 1
        rating.good = good
        picture.good = good
        picture.image = Data([1, 2, 3])
        good.category = category
        order.category = category
        order.store = store
        order.order = 3
        for removed in [false, true] {
            let item = OriginalShoppingSchema.ShoppingListItem()
            context.insert(item)
            item.uniqueId = UUID().uuidString
            item.isRemoved = removed
            item.good = good
            item.list = list
            item.store = store
            item.price = 5.99
            item.quantity = 0.1
            item.isImportant = true
            item.isWeight = true
            item.purchased = true
        }
        try context.save()
    }

    private func writeUnversionedStore(at url: URL, price: Decimal) throws {
        // The second unversioned app schema already had Decimal quantities and prices.
        let schema = Schema(LegacyShoppingSchema.models)
        let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let context = ModelContext(container)
        let first = LegacyShoppingSchema.ShoppingList()
        let second = LegacyShoppingSchema.ShoppingList()
        first.name = "First"
        second.name = "Second"
        context.insert(first)
        context.insert(second)
        let category = LegacyShoppingSchema.Category()
        let store = LegacyShoppingSchema.Store()
        let order = LegacyShoppingSchema.CategoryStoreOrder()
        context.insert(category)
        context.insert(store)
        context.insert(order)
        category.name = "Dairy"
        store.name = "Market"
        order.store = store
        order.category = category
        order.order = 7

        for (rating, lists) in [(4, [first, second]), (1, [second])] {
            let good = LegacyShoppingSchema.Good()
            good.name = "Milk"
            good.canonicalName = "stale"
            good.personalRating = rating
            context.insert(good)
            good.category = category
            // Old reviews and pictures are discarded without overriding the personal rating.
            let review = LegacyShoppingSchema.GoodRating()
            let picture = LegacyShoppingSchema.Picture()
            context.insert(review)
            context.insert(picture)
            review.rating = 3
            review.good = good
            picture.good = good
            picture.image = Data([1, 2, 3])
            for list in lists {
                let item = LegacyShoppingSchema.ShoppingListItem()
                context.insert(item)
                item.list = list
                item.good = good
                item.store = store
                item.price = price
            }
        }
        try context.save()
    }

    private func withStoreURL(_ test: (URL) throws -> Void) throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try test(directory.appending(path: "ShoppingManiac.sqlite"))
    }
}
