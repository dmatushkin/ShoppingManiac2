import Foundation
import SwiftData
import Testing
@testable import ShoppingManiac

@MainActor
struct CatalogModelTests {
    @Test("Filtering out the selected row keeps its detail until a confirmed deletion")
    func filteredSelection() async {
        let repository = StubRepository()
        let good = GoodsItemModel(id: "g", name: "Milk", category: "Dairy")
        repository.goods = [good]
        let list = ListResults<GoodsItemModel>(
            changes: AppChanges(), section: .goods, toasts: ToastCenter(),
            fetch: { try await repository.getGoods(search: $0) },
            remove: { try await repository.removeGood(item: $0) }
        )
        await list.loadIfNeeded()
        list.selectedID = good.id
        list.query.search = "Bread"
        await list.loadIfNeeded()
        #expect(list.items.isEmpty)
        #expect(list.selection == good)
        await list.delete([good])
        #expect(list.selection == nil)
    }

    @Test("Changing a field or reordering members protects the draft until the edits are undone")
    func unsavedChanges() async {
        let repository = StubRepository()
        let good = GoodsItemModel(id: "g", name: "Milk", category: "Dairy")
        let product = CatalogEditorModel(target: .good(good), repository: repository, changes: AppChanges())
        #expect(product.hasUnsavedChanges == false)
        product.categoryName = "Other"
        #expect(product.hasUnsavedChanges)
        product.categoryName = good.category
        #expect(product.hasUnsavedChanges == false)

        let store = StoresItemModel(id: "s", name: "Market")
        repository.storeCategories[store.id] = [
            CategoriesItemModel(id: "1", name: "Dairy"), CategoriesItemModel(id: "2", name: "Produce")
        ]
        let draft = CatalogEditorModel(target: .store(store), repository: repository, changes: AppChanges())
        await draft.loadMembers()
        #expect(draft.hasUnsavedChanges == false)
        draft.members.reverse()
        #expect(draft.hasUnsavedChanges)
        draft.members.reverse()
        #expect(draft.hasUnsavedChanges == false)
    }

    @Test("An unchanged category drops goods reassigned in another tab")
    func refreshCategoryMembers() async {
        let repository = StubRepository()
        let changes = AppChanges()
        let category = CategoriesItemModel(id: "c", name: "Dairy")
        let milk = GoodsItemModel(id: "g", name: "Milk", category: "Dairy")
        repository.categoryGoods[category.id] = [milk]
        let draft = CatalogEditorModel(target: .category(category), repository: repository, changes: changes)
        await draft.loadMembers()
        #expect(draft.members.map(\.id) == [milk.id])

        repository.categoryGoods[category.id] = []
        changes.send([.goods])
        #expect(draft.phase == .loading)
        await draft.loadMembers()
        #expect(draft.members.isEmpty)
        #expect(!draft.hasUnsavedChanges)
        #expect(draft.canSave)
    }

    @Test("A store refreshes category names without replacing a local reorder")
    func refreshStoreMembers() async {
        let repository = StubRepository()
        let changes = AppChanges()
        let store = StoresItemModel(id: "s", name: "Market")
        let dairy = CategoriesItemModel(id: "1", name: "Dairy")
        let produce = CategoriesItemModel(id: "2", name: "Produce")
        repository.storeCategories[store.id] = [dairy, produce]
        let draft = CatalogEditorModel(target: .store(store), repository: repository, changes: changes)
        await draft.loadMembers()
        changes.send([.goods])
        #expect(draft.phase == .ready)

        repository.storeCategories[store.id] = [dairy, CategoriesItemModel(id: produce.id, name: "Fresh")]
        changes.send([.categories])
        await draft.loadMembers()
        #expect(draft.members.map(\.name) == ["Dairy", "Fresh"])
        #expect(!draft.hasUnsavedChanges)

        draft.members.reverse()
        changes.send([.categories])
        await draft.loadMembers()
        #expect(draft.members.map(\.name) == ["Fresh", "Dairy"])
        #expect(draft.hasUnsavedChanges)
    }

    @Test("An open category cannot undo a new assignment made from Goods")
    func categoryConflict() async throws {
        let repository = ShoppingDataStore(modelContainer: try makeInMemoryContainer())
        let dairy = try await repository.saveCategory(item: nil, name: "Dairy", goods: [])
        let changes = AppChanges()
        let draft = CatalogEditorModel(target: .category(dairy), repository: repository, changes: changes)
        await draft.loadMembers()
        draft.name = "Fresh"
        draft.addMember(CatalogSelection(name: "Cheese"))

        let milk = try await repository.saveGood(item: nil, name: "Milk", category: "Dairy")
        changes.send([.goods, .categories])
        #expect(await draft.save() == false)
        #expect(draft.phase == .conflict)
        #expect(draft.canSave == false)
        #expect(draft.saveError == ShoppingError.membershipChanged.errorDescription)
        #expect(try await repository.getCategories(search: "") == [dairy])
        #expect(try await repository.getCategoryGoods(item: dairy) == [milk])
        changes.invalidateAll()
        await draft.loadMembers()
        #expect(draft.phase == .conflict)
        #expect(draft.members.map(\.name) == ["Cheese"])

        draft.requestReload()
        await draft.loadMembers()
        #expect(draft.name == "Fresh")
        #expect(draft.members.map(\.id) == [milk.id])
        #expect(draft.saveError == nil)
        #expect(await draft.save())
        #expect(try await repository.getCategoryGoods(item: dairy).map(\.id) == [milk.id])
    }

    @Test("An open store detects order changes even when the category IDs are unchanged")
    func storeOrderConflict() async throws {
        let repository = ShoppingDataStore(modelContainer: try makeInMemoryContainer())
        let store = try await repository.saveStore(
            item: nil, name: "Market", categories: [.init(name: "Dairy"), .init(name: "Produce")]
        )
        let draft = CatalogEditorModel(target: .store(store), repository: repository, changes: AppChanges())
        await draft.loadMembers()
        draft.name = "Local Market"
        try #require(draft.members.count == 2)
        let reordered = Array(draft.members.reversed())
        _ = try await repository.saveStore(item: store, name: store.name, categories: reordered)

        #expect(await draft.save() == false)
        #expect(draft.phase == .conflict)
        #expect(try await repository.getStores(search: "") == [store])
        #expect(try await repository.getStoreCategories(item: store).map(\.id) == reordered.map(\.id))

        draft.requestReload()
        await draft.loadMembers()
        #expect(draft.name == "Local Market")
        try #require(draft.members == reordered)
        draft.members.removeLast()
        #expect(await draft.save())
        #expect(try await repository.getStoreCategories(item: store).map(\.name) == ["Produce"])
    }

    @Test("An unavailable category membership cannot overwrite stored goods")
    func retryCategoryLoad() async {
        let repository = StubRepository()
        let category = CategoriesItemModel(id: "c", name: "Dairy")
        let milk = GoodsItemModel(id: "g", name: "Milk", category: "Dairy")
        repository.categories = [category]
        repository.categoryGoods[category.id] = [milk]
        repository.getCategoryGoodsError = TestFailure.requested("Load failed")
        let draft = CatalogEditorModel(target: .category(category), repository: repository, changes: AppChanges())

        draft.name = "Fresh"
        #expect(draft.phase == .loading)
        #expect(await draft.save() == false)
        await draft.loadMembers()
        #expect(draft.phase == .failed("Load failed"))
        #expect(await draft.save() == false)
        #expect(repository.categoryGoods[category.id] == [milk])
        #expect(repository.categories == [category])

        repository.getCategoryGoodsError = nil
        await draft.loadMembers()
        #expect(draft.canSave)
        #expect(draft.name == "Fresh")
        #expect(draft.members.map(\.existingID) == [milk.id])
        draft.members.removeAll()
        await draft.loadMembers()
        #expect(draft.members.isEmpty)
        #expect(await draft.save())
        #expect(repository.categoryGoods[category.id]?.isEmpty == true)
    }

    @Test("A store load or save failure keeps the draft open for retry")
    func retryStoreSave() async {
        let repository = StubRepository()
        let store = StoresItemModel(id: "s", name: "Market")
        repository.stores = [store]
        repository.storeCategories[store.id] = [
            CategoriesItemModel(id: "1", name: "Produce"),
            CategoriesItemModel(id: "2", name: "Dairy")
        ]
        let draft = CatalogEditorModel(target: .store(store), repository: repository, changes: AppChanges())

        repository.getStoreCategoriesError = TestFailure.requested("Load failed")
        await draft.loadMembers()
        #expect(draft.phase == .failed("Load failed"))
        #expect(await draft.save() == false)
        repository.getStoreCategoriesError = nil
        await draft.loadMembers()
        draft.name = "New Market"
        draft.members.reverse()
        repository.saveStoreError = TestFailure.requested("Save failed")
        #expect(await draft.save() == false)
        #expect(draft.saveError == "Save failed")
        #expect(draft.name == "New Market")
        #expect(draft.members.map(\.existingID) == ["2", "1"])
        #expect(draft.canSave)

        repository.saveStoreError = nil
        #expect(await draft.save())
        #expect(draft.saveError == nil)
        #expect(draft.phase == .saved)
        #expect(await draft.save() == false)
        #expect(repository.storeCategories[store.id]?.map(\.name) == ["Dairy", "Produce"])
    }

    @Test("A failed good save keeps both edited fields")
    func retryGoodSave() async {
        let repository = StubRepository()
        let draft = CatalogEditorModel(target: .good(nil), repository: repository, changes: AppChanges())
        draft.name = "Oats"
        draft.categoryName = "Breakfast"
        repository.saveGoodError = TestFailure.requested("Save failed")
        #expect(await draft.save() == false)
        #expect(draft.saveError == "Save failed")
        #expect(draft.name == "Oats")
        #expect(draft.categoryName == "Breakfast")
        repository.saveGoodError = nil
        #expect(await draft.save())
        #expect(repository.goods.map(\.name) == ["Oats"])
    }

    @Test("A failed save keeps the new category and does not invalidate the list")
    func retryCategorySave() async {
        let repository = StubRepository()
        let changes = AppChanges()
        let list = ListResults<CategoriesItemModel>(
            changes: changes,
            section: .categories,
            toasts: ToastCenter(),
            fetch: { try await repository.getCategories(search: $0) },
            remove: { try await repository.removeCategory(item: $0) }
        )
        await list.loadIfNeeded()
        let draft = CatalogEditorModel(target: .category(nil), repository: repository, changes: changes)
        draft.name = "Dairy"
        draft.addMember(CatalogSelection(name: "Milk"))
        repository.saveCategoryError = TestFailure.requested("Save failed")
        #expect(await draft.save() == false)
        #expect(draft.saveError == "Save failed")
        #expect(draft.members.map(\.name) == ["Milk"])
        await list.loadIfNeeded()
        #expect(repository.getCategoriesCallCount == 1)

        repository.saveCategoryError = nil
        #expect(await draft.save())
        await list.loadIfNeeded()
        #expect(repository.getCategoriesCallCount == 2)
        #expect(list.items.map(\.name) == ["Dairy"])
    }

    @Test("A failed list load retries without a new search")
    func retryListLoad() async {
        let repository = StubRepository()
        let list = ListResults<StoresItemModel>(
            changes: AppChanges(),
            section: .stores,
            toasts: ToastCenter(),
            fetch: { try await repository.getStores(search: $0) },
            remove: { try await repository.removeStore(item: $0) }
        )
        repository.getStoresError = TestFailure.requested("Load failed")
        await list.loadIfNeeded()
        #expect(list.loadError == "Load failed")
        repository.getStoresError = nil
        repository.stores = [StoresItemModel(id: "s", name: "Market")]
        await list.loadIfNeeded()
        #expect(list.loadError == nil)
        #expect(list.items == repository.stores)
    }

    @Test("Selecting equal names keeps both IDs and prevents duplicate selections")
    func selectSuggestions() async throws {
        let repository = StubRepository()
        repository.goods = [
            GoodsItemModel(id: "1", name: "Milk", category: ""),
            GoodsItemModel(id: "2", name: "Milk", category: "")
        ]
        let draft = CatalogEditorModel(target: .category(nil), repository: repository, changes: AppChanges())
        let suggestions = try await draft.suggestions(for: "mil")
        for selection in suggestions {
            draft.addMember(selection)
            draft.addMember(selection)
        }
        draft.addMember(CatalogSelection(name: " MILK "))
        #expect(draft.members.map(\.existingID) == ["1", "2"])

        repository.categories = [
            CategoriesItemModel(id: "3", name: "Dairy"),
            CategoriesItemModel(id: "4", name: "Dairy")
        ]
        let storeDraft = CatalogEditorModel(target: .store(nil), repository: repository, changes: AppChanges())
        for selection in try await storeDraft.suggestions(for: "dai").reversed() {
            storeDraft.addMember(selection)
        }
        #expect(storeDraft.members.map(\.existingID) == ["4", "3"])
    }

    @Test("Catalog lists load only when their search or relevant data changes")
    func targetedReloads() async {
        let repository = StubRepository()
        let changes = AppChanges()
        let list = ListResults<GoodsItemModel>(
            changes: changes,
            section: .goods,
            toasts: ToastCenter(),
            fetch: { try await repository.getGoods(search: $0) },
            remove: { try await repository.removeGood(item: $0) }
        )
        await list.loadIfNeeded()
        changes.send([.stores, .shoppingLists])
        await list.loadIfNeeded()
        #expect(repository.getGoodsCallCount == 1)

        let draft = CatalogEditorModel(target: .good(nil), repository: repository, changes: changes)
        draft.name = "Milk"
        #expect(await draft.save())
        await list.loadIfNeeded()
        #expect(repository.getGoodsCallCount == 2)
        #expect(list.items.map(\.name) == ["Milk"])

        list.query.search = "Bread"
        await list.loadIfNeeded()
        #expect(list.items.isEmpty)
        list.query.search = ""
        await list.loadIfNeeded()
        await list.delete(list.items)
        await list.loadIfNeeded()
        #expect(list.items.isEmpty)
        #expect(repository.getGoodsCallCount == 5)
    }
}
