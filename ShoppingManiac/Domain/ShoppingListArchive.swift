import Foundation

/// One reference within the goods or stores of a single archive.
/// The number is local to the file and cannot identify a database record.
nonisolated struct ArchiveCatalogReference: Sendable, Equatable, Codable {
    let id: Int
    let isRemoved: Bool
}

/// The values needed to restore a list, including its historical links.
nonisolated struct ShoppingListImport: Sendable, Equatable {
    /// Old files contain only names. New archives retain the two references as well.
    struct Item: Sendable, Equatable {
        let details: ShoppingListItemDetails
        let good: ArchiveCatalogReference?
        let store: ArchiveCatalogReference?
    }

    let name: String
    let date: Date
    let items: [Item]
}

/// Reads complete list snapshots and commits an entire import in one operation.
nonisolated protocol ShoppingListArchiveRepository: Sendable {
    /// Passing nil requests all active lists in display order.
    func archiveSnapshot(for list: ShoppingListModel?) async throws -> [ShoppingListImport]
    func importShoppingLists(_ lists: [ShoppingListImport]) async throws -> [ShoppingListModel]
}

/// Errors that prevent a reliable export or restore.
nonisolated enum ShoppingListArchiveError: LocalizedError, Equatable {
    case emptyBackup
    case missingGood(list: String)
    case invalidReference

    var errorDescription: String? {
        switch self {
        case .emptyBackup:
            "Nothing to back up"
        case .missingGood(let list):
            "An item in “\(list)” has no name. Rename or remove that item and try again."
        case .invalidReference:
            "The file contains inconsistent item or store references. Choose another copy."
        }
    }
}
