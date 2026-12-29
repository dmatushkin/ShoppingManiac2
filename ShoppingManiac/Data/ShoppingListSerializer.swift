//
//  ShoppingListSerializer.swift
//  ShoppingManiac2
//
//  Created by Dmitry Matyushkin on 25.01.2022.
//

import Foundation

actor ShoppingListSerializer {
    enum ImportError: Error, Equatable, LocalizedError {
        case invalidDate(String)
        case missingImportedList
        case unsupportedListVersion(Int)
        case unsupportedBackupVersion(Int)

        var errorDescription: String? {
            switch self {
            case .invalidDate(let value):
                "Invalid shopping list date: \(value)"
            case .missingImportedList:
                "The shopping list was not imported."
            case .unsupportedListVersion(let version):
                "Unsupported shopping list file version: \(version)"
            case .unsupportedBackupVersion(let version):
                "Unsupported backup file version: \(version)"
            }
        }
    }

    private let repository: any ShoppingListArchiveRepository

    /// Creates a serializer for the repository that owns the shopping lists.
    init(repository: any ShoppingListArchiveRepository) {
        self.repository = repository
    }

    /// Version 4 adds file-local catalog references and removal flags.
    private static let currentVersion = 4

    private static func includesReferences(version: Int?) -> Bool {
        (version ?? 0) >= 4
    }

    private struct Backup: Codable {
        let version: Int?
        let lists: [ShoppingListJsonModel]

        init(lists: [ShoppingListJsonModel]) {
            self.version = ShoppingListSerializer.currentVersion
            self.lists = lists
        }
    }

    private struct ShoppingListJsonModel: Codable {
        let version: Int?
        let name: String
        let date: String
        let items: [ShoppingListItemJsonModel]

        init(name: String, date: String, items: [ShoppingListItemJsonModel]) {
            self.version = ShoppingListSerializer.currentVersion
            self.name = name
            self.date = date
            self.items = items
        }
    }

    private struct ShoppingListItemJsonModel: Codable {
        let good: String
        let store: String
        let price: Decimal
        let purchased: Bool
        let quantity: Decimal
        let isWeight: Bool
        let isImportant: Bool
        /// Earlier files, including version 3, omitted item ratings.
        let rating: Int?
        let goodReference: ArchiveCatalogReference?
        let storeReference: ArchiveCatalogReference?
    }

    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    private static func exportedDate(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    private static func importedDate(_ string: String) throws -> Date {
        let fractionalFormatter = ISO8601DateFormatter()
        fractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractionalFormatter.date(from: string) {
            return date
        }

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        if let date = formatter.date(from: string) {
            return date
        }

        let legacyFormatter = DateFormatter()
        legacyFormatter.dateStyle = .medium
        legacyFormatter.timeStyle = .medium
        if let date = legacyFormatter.date(from: string) {
            return date
        }

        throw ImportError.invalidDate(string)
    }

    private static func validateListVersion(_ version: Int?) throws {
        guard let version else { return }
        guard version <= currentVersion else {
            throw ImportError.unsupportedListVersion(version)
        }
    }

    private static func validateBackupVersion(_ version: Int?) throws {
        guard let version else { return }
        guard version <= currentVersion else {
            throw ImportError.unsupportedBackupVersion(version)
        }
    }

    /// Encodes raw quantities, prices and links from the same store snapshot.
    private static func archive(_ list: ShoppingListImport) -> ShoppingListJsonModel {
        let items = list.items.map { item in
            let details = item.details
            return ShoppingListItemJsonModel(
                good: details.name,
                store: details.store,
                price: details.price,
                purchased: details.isPurchased,
                quantity: details.amount,
                isWeight: details.isWeight,
                isImportant: details.isImportant,
                rating: details.rating,
                goodReference: item.good,
                storeReference: item.store
            )
        }
        return ShoppingListJsonModel(name: list.name, date: exportedDate(list.date), items: items)
    }

    /// Rejects incomplete version 4 references before writing any lists.
    private static func shoppingListImport(from jsonModel: ShoppingListJsonModel) throws -> ShoppingListImport {
        try validateListVersion(jsonModel.version)
        let hasReferences = includesReferences(version: jsonModel.version)
        let items = try jsonModel.items.map { item in
            if hasReferences {
                guard item.goodReference != nil,
                      item.store.shoppingNormalizedName.isEmpty == (item.storeReference == nil) else {
                    throw ShoppingListArchiveError.invalidReference
                }
            }
            let details = ShoppingListItemDetails(
                name: item.good,
                amount: item.quantity,
                store: item.store,
                isWeight: item.isWeight,
                price: item.price,
                isImportant: item.isImportant,
                isPurchased: item.purchased,
                rating: item.rating ?? 0
            )
            return ShoppingListImport.Item(
                details: details,
                good: hasReferences ? item.goodReference : nil,
                store: hasReferences ? item.storeReference : nil
            )
        }
        return ShoppingListImport(
            name: jsonModel.name,
            date: try importedDate(jsonModel.date),
            items: items
        )
    }

    /// Shares one active list, resolving its current state in the repository.
    func exportList(listModel: ShoppingListModel) async throws -> Data {
        guard let list = try await repository.archiveSnapshot(for: listModel).first else {
            throw ShoppingError.unableToGetShoppingList
        }
        return try Self.makeEncoder().encode(Self.archive(list))
    }

    /// Imports one list and returns its newly assigned identity.
    func importList(data: Data) async throws -> ShoppingListModel {
        let jsonModel = try JSONDecoder().decode(ShoppingListJsonModel.self, from: data)
        let importModel = try Self.shoppingListImport(from: jsonModel)
        guard let list = try await repository.importShoppingLists([importModel]).first else {
            throw ImportError.missingImportedList
        }
        return list
    }

    /// Takes the list index and every row in one read before encoding.
    func exportBackup() async throws -> Data {
        let lists = try await repository.archiveSnapshot(for: nil)
        guard !lists.isEmpty else { throw ShoppingListArchiveError.emptyBackup }
        let backup = Backup(lists: lists.map(Self.archive))
        return try Self.makeEncoder().encode(backup)
    }

    /// Validates all lists before submitting them for a single transactional import.
    func importBackup(data: Data) async throws -> [ShoppingListModel] {
        let backup = try JSONDecoder().decode(Backup.self, from: data)
        try Self.validateBackupVersion(backup.version)
        let hasReferences = Self.includesReferences(version: backup.version)
        let imports = try backup.lists.map { list in
            let input = try Self.shoppingListImport(from: list)
            // A missing list version in a current file must not discard its references.
            guard Self.includesReferences(version: list.version) == hasReferences else {
                throw ShoppingListArchiveError.invalidReference
            }
            return input
        }
        return try await repository.importShoppingLists(imports)
    }
}
