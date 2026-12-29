import Foundation
import Observation

@MainActor
@Observable
final class EditShoppingListItemViewModel {
    var itemName: String {
        didSet {
            if oldValue != itemName { selectedGoodID = nil }
        }
    }
    var storeName: String {
        didSet {
            if oldValue != storeName { selectedStoreID = nil }
        }
    }
    var amount: String
    var isWeight: Bool
    var price: String
    var isImportant: Bool
    var rating: Int
    // Only explicit picks override the original links when saving an existing item.
    private(set) var selectedGoodID: String?
    private(set) var selectedStoreID: String?
    private(set) var validationError: String?

    private let catalog: any CatalogRepository
    private let isPurchased: Bool

    init(item: ShoppingListItemModel?, catalog: any CatalogRepository) {
        self.catalog = catalog
        itemName = item?.title ?? ""
        storeName = item?.store ?? ""
        amount = item.map { ShoppingDecimal.format($0.amount) } ?? ""
        price = item.map { ShoppingDecimal.format($0.price) } ?? ""
        isWeight = item?.isWeight ?? false
        isImportant = item?.isImportant ?? false
        rating = item?.rating ?? 0
        isPurchased = item?.isPurchased ?? false
    }

    /// Blank fields use the original defaults. Invalid nonempty fields require correction.
    func validatedDetails() -> ShoppingListItemDetails? {
        validationError = nil
        guard !itemName.shoppingNormalizedName.isEmpty else { return nil }
        guard let quantity = amount.shoppingNormalizedName.isEmpty ? 1 : ShoppingDecimal.parse(amount) else {
            validationError = "Enter a valid amount."
            return nil
        }
        guard let cost = price.shoppingNormalizedName.isEmpty ? 0 : ShoppingDecimal.parse(price) else {
            validationError = "Enter a valid price."
            return nil
        }
        return ShoppingListItemDetails(
            name: itemName, amount: quantity, store: storeName, isWeight: isWeight,
            price: cost, isImportant: isImportant, isPurchased: isPurchased, rating: rating,
            goodID: selectedGoodID, storeID: selectedStoreID
        )
    }

    /// Keep matching catalog records distinct, even when their names are identical.
    func suggestedGoods(for query: String) async throws -> [GoodsItemModel] {
        try await catalog.getGoods(search: query, limit: 20)
    }

    /// Return stores in catalog search order with their local IDs.
    func suggestedStores(for query: String) async throws -> [StoresItemModel] {
        try await catalog.getStores(search: query, limit: 20)
    }

    /// Link the draft to the selected good until the user edits its name.
    func selectGood(_ good: GoodsItemModel) {
        itemName = good.name
        selectedGoodID = good.id
    }

    /// Link the draft to the selected store until the user edits its name.
    func selectStore(_ store: StoresItemModel) {
        storeName = store.name
        selectedStoreID = store.id
    }
}
