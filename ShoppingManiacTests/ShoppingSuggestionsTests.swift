import Foundation
import Testing
@testable import ShoppingManiac

@MainActor
struct ShoppingSuggestionsTests {
    @Test("Exact name matches retain every category and catalog ID")
    func sameNameSuggestions() async throws {
        let repository = StubRepository()
        repository.goods = [
            GoodsItemModel(id: "milk-1", name: "Milk", category: "Dairy"),
            GoodsItemModel(id: "milk-2", name: "Milk", category: "Plant based")
        ]
        repository.stores = [
            StoresItemModel(id: "market-1", name: "Market"),
            StoresItemModel(id: "market-2", name: "Market")
        ]
        let editor = EditShoppingListItemViewModel(item: nil, catalog: repository)
        editor.itemName = "Milk"
        editor.storeName = "Market"
        let goods = try await editor.suggestedGoods(for: editor.itemName)
        let stores = try await editor.suggestedStores(for: editor.storeName)
        try #require(goods == repository.goods)
        try #require(stores == repository.stores)
        let typed = try #require(editor.validatedDetails())
        #expect(typed.goodID == nil)
        #expect(typed.storeID == nil)

        editor.selectGood(goods[1])
        editor.selectStore(stores[1])
        editor.amount = "2"
        let picked = try #require(editor.validatedDetails())
        #expect(picked.name == "Milk")
        #expect(picked.goodID == "milk-2")
        #expect(picked.store == "Market")
        #expect(picked.storeID == "market-2")
    }

    @Test("Changing a field clears only its own pick, even if the user retypes the name")
    func editingPickedNames() throws {
        let editor = EditShoppingListItemViewModel(item: nil, catalog: StubRepository())
        let good = GoodsItemModel(id: "g", name: "Milk", category: "Dairy")
        let store = StoresItemModel(id: "s", name: "Market")
        editor.selectGood(good)
        editor.selectStore(store)
        editor.itemName = "Bread"
        editor.itemName = good.name
        let editedGood = try #require(editor.validatedDetails())
        #expect(editedGood.goodID == nil)
        #expect(editedGood.storeID == store.id)

        editor.selectGood(good)
        editor.storeName = ""
        let removedStore = try #require(editor.validatedDetails())
        #expect(removedStore.goodID == good.id)
        #expect(removedStore.storeID == nil)
        #expect(removedStore.store.isEmpty)
    }

    @Test("Only an explicit suggestion changes an existing link to a same-name record")
    func replacingExistingLinks() throws {
        let item = ShoppingListItemModel(
            id: "item", title: "Milk", store: "Market", category: "Dairy",
            categoryStoreOrder: nil, isPurchased: false, amount: 1, isWeight: false,
            price: 0, isImportant: false, rating: 0, goodID: "original-g", storeID: "original-s"
        )
        let editor = EditShoppingListItemViewModel(item: item, catalog: StubRepository())
        editor.price = "3"
        let unpicked = try #require(editor.validatedDetails())
        #expect(unpicked.goodID == nil)
        #expect(unpicked.storeID == nil)
        #expect(!unpicked.changesGood(from: item))
        #expect(!unpicked.changesStore(from: item))

        editor.selectGood(GoodsItemModel(id: "new-g", name: item.title, category: "Other"))
        editor.selectStore(StoresItemModel(id: "new-s", name: item.store))
        let picked = try #require(editor.validatedDetails())
        #expect(picked.changesGood(from: item))
        #expect(picked.changesStore(from: item))
    }
}
