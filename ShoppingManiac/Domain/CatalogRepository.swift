nonisolated protocol CatalogRepository: Sendable {
    func getGoods(search: String, limit: Int?) async throws -> [GoodsItemModel]
    func saveGood(item: GoodsItemModel?, name: String, category: String) async throws -> GoodsItemModel
    func removeGood(item: GoodsItemModel) async throws

    func getCategories(search: String, limit: Int?) async throws -> [CategoriesItemModel]
    func getCategoryGoods(item: CategoriesItemModel) async throws -> [GoodsItemModel]
    /// Reject edits when the set of linked goods has changed since the draft loaded.
    func saveCategory(
        item: CategoriesItemModel?, name: String, goods: [CatalogSelection], expectedGoodIDs: Set<String>?
    ) async throws -> CategoriesItemModel
    func removeCategory(item: CategoriesItemModel) async throws

    func getStores(search: String, limit: Int?) async throws -> [StoresItemModel]
    func getStoreCategories(item: StoresItemModel) async throws -> [CategoriesItemModel]
    /// Reject edits when the linked categories or their order have changed.
    func saveStore(
        item: StoresItemModel?, name: String, categories: [CatalogSelection], expectedCategoryIDs: [String]?
    ) async throws -> StoresItemModel
    func removeStore(item: StoresItemModel) async throws
}

extension CatalogRepository {
    nonisolated func getGoods(search: String) async throws -> [GoodsItemModel] {
        try await getGoods(search: search, limit: nil)
    }

    nonisolated func getCategories(search: String) async throws -> [CategoriesItemModel] {
        try await getCategories(search: search, limit: nil)
    }

    nonisolated func getStores(search: String) async throws -> [StoresItemModel] {
        try await getStores(search: search, limit: nil)
    }
}
