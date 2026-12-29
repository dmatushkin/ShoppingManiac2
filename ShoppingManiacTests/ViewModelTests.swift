import Combine
import Foundation
import Testing
@testable import ShoppingManiac

@MainActor
struct ViewModelTests {
    private let repository = StubRepository()
    private let changes = AppChanges()
    private let toasts = ToastCenter()
    private let exporter = StubShoppingListExporter()

    private func listModel() -> ShoppingListViewModel {
        ShoppingListViewModel(
            list: makeList(), repository: repository, exporter: exporter,
            changes: changes, toasts: toasts
        )
    }

    private func details() -> ShoppingListItemDetails {
        ShoppingListItemDetails(
            name: "Milk", amount: 2, store: "", isWeight: false,
            price: 3, isImportant: false, isPurchased: false, rating: 4
        )
    }

    @Test("List creation, import invalidation, cancellation and deletion each update the right screen")
    func shoppingModelSuccessPaths() async throws {
        let model = ShoppingModel(repository: repository, changes: changes, toasts: toasts)
        await model.lists.loadIfNeeded()
        repository.shoppingLists = [makeList(name: "First")]
        changes.send([.shoppingLists])
        await model.lists.loadIfNeeded()
        #expect(model.lists.items.map(\.name) == ["First"])

        model.showAddSheet = true
        await model.addItem(name: "")
        #expect(!model.showAddSheet)
        let opened = try #require(model.lists.selection)
        #expect(!opened.title.isEmpty)
        await model.lists.loadIfNeeded()
        #expect(model.lists.items.count == 2)
        #expect(model.lists.selectedID == opened.id)

        model.showAddSheet = true
        model.cancelAddingItem()
        #expect(!model.showAddSheet)
        await model.lists.delete([opened])
        #expect(model.lists.selection == nil)
        await model.lists.loadIfNeeded()
        #expect(model.lists.items.map(\.name) == ["First"])
        #expect(repository.getShoppingListsCallCount == 4)
    }

    @Test("List errors remain recoverable without closing the creation sheet")
    func shoppingModelErrorPaths() async {
        let model = ShoppingModel(repository: repository, changes: changes, toasts: toasts)
        repository.getShoppingListsError = TestFailure.requested("Read failed")
        await model.lists.loadIfNeeded()
        #expect(model.lists.loadError == "Read failed")
        repository.getShoppingListsError = nil
        repository.addShoppingListError = TestFailure.requested("Write failed")
        model.showAddSheet = true
        await model.addItem(name: "Groceries")
        #expect(model.showAddSheet)
        #expect(model.saveError == "Write failed")
        #expect(model.lists.selection == nil)
        model.cancelAddingItem()
        #expect(model.saveError == nil)

        var message: ToastMessage?
        let subscription = toasts.toastMessages.sink { message = $0 }
        defer { subscription.cancel() }
        repository.removeShoppingListError = TestFailure.requested("Delete failed")
        await model.lists.delete([makeList()])
        #expect(message?.detail == "Delete failed")
    }

    @Test("The selected list survives failures and clears when a refresh confirms its removal")
    func shoppingListSelection() async {
        let lists = ShoppingModel(repository: repository, changes: changes, toasts: toasts).lists
        let first = makeList(id: "first", name: "Weekly")
        let second = makeList(id: "second", name: "Weekly")
        repository.shoppingLists = [first, second]
        await lists.loadIfNeeded()
        lists.selectedID = second.id
        #expect(lists.selection == second)

        await lists.delete([first])
        #expect(lists.selection == second)
        repository.removeShoppingListError = TestFailure.requested("Busy")
        await lists.delete([second])
        #expect(lists.selection == second)

        repository.getShoppingListsError = TestFailure.requested("Unavailable")
        await lists.refresh()
        #expect(lists.selection == second)
        repository.getShoppingListsError = nil
        repository.shoppingLists = []
        await lists.refresh()
        #expect(lists.selection == nil)
    }

    @Test("Changing a quantity and rating leaves catalog searches intact")
    func editItemWithoutCatalogChanges() async {
        let model = listModel()
        var invalidations = 0
        let subscription = changes.publisher(for: .goods)
            .merge(with: changes.publisher(for: .stores))
            .sink { invalidations += 1 }
        defer { subscription.cancel() }

        let item = makeShoppingItem(title: "Milk", amount: 1, rating: 1)
        model.itemToShow = item
        await model.save(details(), editing: item)
        #expect(repository.editedShoppingListItems == [details()])
        #expect(invalidations == 0)
    }

    @Test("A committed add followed by a failed read closes the editor and retries only the read")
    func retryAfterCommittedAdd() async {
        let model = listModel()
        var invalidations = 0
        let subscription = changes.publisher(for: .goods).sink { invalidations += 1 }
        defer { subscription.cancel() }

        model.showAddSheet = true
        repository.getShoppingListItemsError = TestFailure.requested("Refresh failed")
        await model.save(details(), editing: nil)
        #expect(!model.showAddSheet)
        #expect(model.saveError == nil)
        #expect(model.refreshError == "Refresh failed")
        #expect(invalidations == 1)

        repository.getShoppingListItemsError = nil
        await model.reload()
        #expect(model.refreshError == nil)
        #expect(model.output.items.map(\.title) == ["Milk"])
        #expect(repository.addedShoppingListItems == [details()])
        #expect(repository.getShoppingListItemsCallCount == 2)
        #expect(invalidations == 1)
    }

    @Test("The next editor can save while the first read is still pending")
    func delayedRefresh() async {
        let model = listModel()
        let (started, signal) = AsyncStream<Void>.makeStream()
        let (resume, release) = AsyncStream<Void>.makeStream()
        repository.beforeReadingItems = {
            signal.finish()
            for await _ in resume {}
        }
        model.showAddSheet = true
        let firstSave = Task { await model.save(details(), editing: nil) }
        for await _ in started {}
        #expect(!model.isSaving)
        #expect(!model.showAddSheet)
        repository.beforeReadingItems = nil
        model.showAddSheet = true
        await model.save(details(), editing: nil)
        #expect(repository.addedShoppingListItems.count == 2)
        #expect(!model.showAddSheet)
        release.finish()
        await firstSave.value
        #expect(model.output.items.count == 2)
    }

    @Test("Failed writes preserve the item editor and skip refresh")
    func failedSave() async {
        let model = listModel()
        let item = makeShoppingItem()
        repository.addShoppingListItemError = TestFailure.requested("Cannot add")
        model.showAddSheet = true
        await model.save(details(), editing: nil)
        #expect(model.showAddSheet)
        #expect(model.saveError == "Cannot add")
        model.closeEditor()
        #expect(model.saveError == nil)

        repository.editShoppingListItemError = TestFailure.requested("Cannot edit")
        model.itemToShow = item
        await model.save(details(), editing: item)
        #expect(model.itemToShow?.id == item.id)
        #expect(model.saveError == "Cannot edit")
        #expect(repository.getShoppingListItemsCallCount == 0)
    }

    @Test("Edit, purchase and delete keep refresh errors separate from write errors")
    func itemActions() async {
        let model = listModel()
        let item = makeShoppingItem()
        model.itemToShow = item
        repository.getShoppingListItemsError = TestFailure.requested("Unavailable")
        await model.save(details(), editing: item)
        #expect(model.itemToShow == nil)
        #expect(model.refreshError == "Unavailable")
        #expect(repository.editedShoppingListItems == [details()])

        await model.togglePurchased(item: item)
        await model.removeShoppingListItem(item: item)
        #expect(repository.toggledShoppingListItems.count == 1)
        #expect(repository.removedShoppingListItems.count == 1)
        #expect(repository.getShoppingListItemsCallCount == 3)
        var messages: [ToastMessage] = []
        let subscription = toasts.toastMessages.sink { messages.append($0) }
        defer { subscription.cancel() }
        repository.togglePurchasedShoppingListItemError = TestFailure.requested("Cannot toggle")
        repository.removeShoppingListItemError = TestFailure.requested("Cannot delete")
        await model.togglePurchased(item: item)
        await model.removeShoppingListItem(item: item)
        #expect(messages.compactMap(\.detail) == ["Cannot toggle", "Cannot delete"])
        #expect(repository.getShoppingListItemsCallCount == 3)
    }

    @Test("Editing preserves stored decimals and validates the whole number")
    func editorValues() throws {
        let item = makeShoppingItem(
            title: "Milk", store: "Market", isPurchased: true, amount: 0.125,
            isWeight: true, price: 1234.0625, isImportant: true, rating: 5
        )
        let editor = EditShoppingListItemViewModel(item: item, catalog: repository)
        let values = try #require(editor.validatedDetails())
        #expect(values.name == item.title)
        #expect(values.store == item.store)
        #expect(values.amount == item.amount)
        #expect(values.price == item.price)
        #expect(values.rating == 5)
        #expect(values.isWeight && values.isPurchased && values.isImportant)
        editor.amount = "12kg"
        #expect(editor.validatedDetails() == nil)
        #expect(editor.validationError != nil)
        editor.amount = ""
        editor.price = "bad"
        #expect(editor.validatedDetails() == nil)
        editor.price = ""
        let defaults = try #require(editor.validatedDetails())
        #expect(defaults.amount == 1)
        #expect(defaults.price == 0)
        #expect(editor.validationError == nil)
    }

    @Test("Sharing and backup report failures and stop loading")
    func fileActions() async throws {
        var messages: [ToastMessage] = []
        let subscription = toasts.toastMessages.sink { messages.append($0) }
        defer { subscription.cancel() }
        let model = listModel()
        let about = AboutModel(exporter: exporter, toasts: toasts)
        exporter.exportBackupError = ShoppingListArchiveError.emptyBackup
        await about.makeBackup()
        #expect(messages.last?.title == "Nothing to back up")
        exporter.exportBackupError = TestFailure.requested("Backup failed")
        await about.makeBackup()
        #expect(messages.last?.detail == "Backup failed")
        exporter.exportListError = TestFailure.requested("Share failed")
        await model.shareByFile()
        #expect(messages.last?.detail == "Share failed")
        #expect(!model.isLoading && !about.isLoading)

        exporter.exportBackupError = nil
        exporter.exportListError = nil
        await model.shareByFile()
        await about.makeBackup()
        let listURL = try #require(model.dataToShare?.url)
        let backupURL = try #require(about.dataToShare?.url)
        #expect(listURL.pathExtension == "smstorage")
        #expect(backupURL.pathExtension == "smbackup")
        #expect(exporter.exportedLists == [model.list])
        #expect(exporter.exportedBackups == 1)
        #expect(!model.isLoading && !about.isLoading)
    }
}
