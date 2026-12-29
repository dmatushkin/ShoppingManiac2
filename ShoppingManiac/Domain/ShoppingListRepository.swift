import Foundation

nonisolated struct ShoppingListItemDetails: Sendable, Equatable {
    let name: String
    let amount: Decimal
    let store: String
    let isWeight: Bool
    let price: Decimal
    let isImportant: Bool
    let isPurchased: Bool
    let rating: Int
    let goodID: String?
    let storeID: String?

    init(
        name: String,
        amount: Decimal,
        store: String,
        isWeight: Bool,
        price: Decimal,
        isImportant: Bool,
        isPurchased: Bool,
        rating: Int,
        goodID: String? = nil,
        storeID: String? = nil
    ) {
        self.name = name
        self.amount = amount
        self.store = store
        self.isWeight = isWeight
        self.price = price
        self.isImportant = isImportant
        self.isPurchased = isPurchased
        self.rating = rating
        self.goodID = goodID
        self.storeID = storeID
    }

    func changesGood(from original: ShoppingListItemModel?) -> Bool {
        if let goodID { return goodID != original?.goodID }
        return name.shoppingCanonicalName != original?.title.shoppingCanonicalName
    }

    func changesStore(from original: ShoppingListItemModel?) -> Bool {
        if let storeID { return storeID != original?.storeID }
        return store.shoppingCanonicalName != (original?.store.shoppingCanonicalName ?? "")
    }
}

nonisolated protocol ShoppingListRepository: Sendable {
    func getShoppingLists() async throws -> [ShoppingListModel]
    func addShoppingList(name: String, date: Date) async throws -> ShoppingListModel
    func removeShoppingList(_ item: ShoppingListModel) async throws
    func getShoppingListItems(list: ShoppingListModel) async throws -> [ShoppingListItemModel]
    func addShoppingListItem(list: ShoppingListModel, details: ShoppingListItemDetails) async throws
    func editShoppingListItem(item: ShoppingListItemModel, details: ShoppingListItemDetails) async throws
    func removeShoppingListItem(item: ShoppingListItemModel) async throws
    func togglePurchasedShoppingListItem(item: ShoppingListItemModel) async throws
}
