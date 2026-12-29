import Combine
import Foundation
import Observation

/// An editable draft independent of the catalog list that opened it.
@MainActor
@Observable
final class CatalogEditorModel: Identifiable {
    enum Target {
        case good(GoodsItemModel?)
        case category(CategoriesItemModel?)
        case store(StoresItemModel?)
    }

    enum Phase: Equatable {
        case loading
        case failed(String)
        case conflict
        case ready
        case saving
        case saved
    }

    let target: Target
    let isNew: Bool
    var name: String
    var categoryName = ""
    var members: [CatalogSelection] = []
    private(set) var phase: Phase
    private(set) var saveError: String?
    /// A change during a fetch also needs a fresh member snapshot.
    private(set) var memberRevision = 0
    @ObservationIgnored private var loadedMemberIDs: [String]?
    @ObservationIgnored private var memberChanges: AnyCancellable?
    private let repository: any CatalogRepository
    private let changes: AppChanges

    init(target: Target, repository: any CatalogRepository, changes: AppChanges) {
        self.target = target
        self.repository = repository
        self.changes = changes
        switch target {
        case .good(let item):
            name = item?.name ?? ""
            categoryName = item?.category ?? ""
            isNew = item == nil
            phase = .ready
        case .category(let item):
            name = item?.name ?? ""
            isNew = item == nil
            phase = item == nil ? .ready : .loading
            if item != nil { observeMembers(in: .goods) }
        case .store(let item):
            name = item?.name ?? ""
            isNew = item == nil
            phase = item == nil ? .ready : .loading
            if item != nil { observeMembers(in: .categories) }
        }
    }

    var canSave: Bool {
        phase == .ready && !name.shoppingNormalizedName.isEmpty
    }

    /// Keep another sidebar selection from replacing an in-progress edit.
    var hasUnsavedChanges: Bool {
        switch target {
        case .good(let item):
            return name != (item?.name ?? "") || categoryName != (item?.category ?? "")
        case .category(let item):
            return name != (item?.name ?? "") || members.map(\.id) != (loadedMemberIDs ?? [])
        case .store(let item):
            return name != (item?.name ?? "") || members.map(\.id) != (loadedMemberIDs ?? [])
        }
    }

    /// Remember changes even when the editor's tab is off screen.
    private func observeMembers(in section: AppChanges.Change) {
        memberChanges = changes.publisher(for: section).sink { [weak self] in
            guard let self, phase == .loading || (phase == .ready && !hasUnsavedChanges) else { return }
            phase = .loading
            memberRevision += 1
        }
    }

    /// Only an explicit reload can replace a conflicting membership draft.
    func requestReload() {
        switch phase {
        case .failed, .conflict:
            saveError = nil
            phase = .loading
            memberRevision += 1
        case .loading, .ready, .saving, .saved:
            return
        }
    }

    /// Keep a failed load distinct from the user intentionally removing every member.
    func loadMembers() async {
        switch phase {
        case .loading, .failed:
            phase = .loading
        case .ready, .saving, .saved, .conflict:
            return
        }

        let revision = memberRevision
        do {
            let loaded: [CatalogSelection]
            switch target {
            case .category(let item?):
                loaded = try await repository.getCategoryGoods(item: item).map(CatalogSelection.init)
            case .store(let item?):
                loaded = try await repository.getStoreCategories(item: item).map(CatalogSelection.init)
            default:
                return
            }
            guard !Task.isCancelled, revision == memberRevision else { return }
            members = loaded
            loadedMemberIDs = loaded.map(\.id)
            phase = .ready
        } catch {
            guard !Task.isCancelled, revision == memberRevision else { return }
            phase = .failed(error.localizedDescription)
        }
    }

    /// Resolve a picked suggestion by identity, keeping equal names selectable.
    func suggestions(for search: String) async throws -> [CatalogSelection] {
        switch target {
        case .category:
            return try await repository.getGoods(search: search, limit: 20).map(CatalogSelection.init)
        case .store:
            return try await repository.getCategories(search: search, limit: 20).map(CatalogSelection.init)
        case .good:
            return []
        }
    }

    /// Compare typed names only when the two records cannot be compared by ID.
    func addMember(_ selection: CatalogSelection) {
        guard phase == .ready, !selection.name.shoppingNormalizedName.isEmpty else { return }
        let isDuplicate = members.contains { member in
            if let existingID = member.existingID, let selectedID = selection.existingID {
                return existingID == selectedID
            }
            return member.name.shoppingCanonicalName == selection.name.shoppingCanonicalName
        }
        guard !isDuplicate else { return }
        members.append(selection)
        if case .category = target {
            members.sort { $0.name < $1.name }
        }
    }

    /// Return true only after a committed save. Failed drafts remain editable.
    func save() async -> Bool {
        guard canSave else { return false }
        phase = .saving
        saveError = nil
        let normalizedName = name.shoppingNormalizedName
        do {
            switch target {
            case .good(let item):
                _ = try await repository.saveGood(item: item, name: normalizedName, category: categoryName.shoppingNormalizedName)
                changes.send([.goods, .categories, .items])
            case .category(let item):
                _ = try await repository.saveCategory(
                    item: item, name: normalizedName, goods: members,
                    expectedGoodIDs: loadedMemberIDs.map { Set($0) }
                )
                changes.send([.categories, .goods, .items])
            case .store(let item):
                _ = try await repository.saveStore(
                    item: item, name: normalizedName, categories: members, expectedCategoryIDs: loadedMemberIDs
                )
                changes.send([.stores, .categories, .items])
            }
            phase = .saved
            return true
        } catch {
            saveError = error.localizedDescription
            phase = (error as? ShoppingError) == .membershipChanged ? .conflict : .ready
            return false
        }
    }
}
