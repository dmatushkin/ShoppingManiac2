import Foundation
import SwiftData

/// The shared fields needed for catalog lookup. SwiftData predicates use concrete model types.
nonisolated protocol CatalogRecord: PersistentModel {
    var name: String { get set }
    var canonicalName: String { get set }
    var isRemoved: Bool { get }
    static func matching(_ names: [String]) -> Predicate<Self>
}

extension Good: CatalogRecord {
    static func matching(_ names: [String]) -> Predicate<Good> {
        #Predicate { !$0.isRemoved && names.contains($0.canonicalName) }
    }
}

extension Category: CatalogRecord {
    static func matching(_ names: [String]) -> Predicate<Category> {
        #Predicate { !$0.isRemoved && names.contains($0.canonicalName) }
    }
}

extension Store: CatalogRecord {
    static func matching(_ names: [String]) -> Predicate<Store> {
        #Predicate { !$0.isRemoved && names.contains($0.canonicalName) }
    }
}

extension ShoppingDataStore {
    private func matches<T: CatalogRecord>(_ type: T.Type, key: String) throws -> [T] {
        var descriptor = FetchDescriptor<T>(predicate: T.matching([key]))
        descriptor.fetchLimit = 2
        return try operationContext.fetch(descriptor)
    }

    func activeRecord<T: CatalogRecord>(id: String, or error: ShoppingError) throws -> T {
        let selected: T = try record(id: id, or: error)
        guard !selected.isRemoved else { throw error }
        return selected
    }

    private func insert<T: CatalogRecord>(_ record: T) -> T {
        operationContext.insert(record)
        return record
    }

    /// Explicit creation must never reuse and overwrite an active catalog entry.
    func saveRecord<T: CatalogRecord>(
        item: (any CatalogItem)?, name: String, invalidName: ShoppingError, missing: ShoppingError, create: (String) -> T
    ) throws -> T {
        let name = name.shoppingNormalizedName
        guard !name.isEmpty else { throw invalidName }
        let key = name.shoppingCanonicalName
        let current: T? = try item.map { try activeRecord(id: $0.id, or: missing) }
        if let current, let item {
            // A membership-only edit must not restore a name changed on another device.
            let original = item.name.shoppingNormalizedName
            if name == original || current.name == name { return current }
            guard current.name.shoppingNormalizedName == original else { throw ShoppingError.catalogNameChanged }
        }
        if current?.canonicalName != key, try !matches(T.self, key: key).isEmpty {
            throw ShoppingError.duplicateName(name)
        }
        if let current {
            current.name = name
            current.canonicalName = key
            return current
        }
        return insert(create(name))
    }

    /// Imports and free-text links may reuse entries, without renaming them.
    func resolve<T: CatalogRecord>(name: String, create: (String) -> T) throws -> T {
        let candidates = try matches(T.self, key: name.shoppingCanonicalName)
        guard candidates.count < 2 else { throw ShoppingError.ambiguousName(name) }
        return candidates.first ?? insert(create(name))
    }

    /// Resolve a batch with a single lookup per entity type.
    func resolve<T: CatalogRecord>(names: [String], create: (String) -> T) throws -> [String: T] {
        let keys = Set(names.map(\.shoppingCanonicalName)).subtracting([""])
        guard !keys.isEmpty else { return [:] }
        let matches = try operationContext.fetch(FetchDescriptor<T>(predicate: T.matching(Array(keys))))
        var records = [String: T]()
        for match in matches {
            guard records[match.canonicalName] == nil else { throw ShoppingError.ambiguousName(match.name) }
            records[match.canonicalName] = match
        }
        for name in names {
            let key = name.shoppingCanonicalName
            if !key.isEmpty, records[key] == nil {
                records[key] = insert(create(name.shoppingNormalizedName))
            }
        }
        return records
    }

    /// Keep persisted identity through edits and resolve only the new names.
    func members<T: CatalogRecord>(
        _ selections: [CatalogSelection], missing: ShoppingError, create: (String) -> T
    ) throws -> [T] {
        let names = selections.filter { $0.existingID == nil }.map(\.name)
        let byName = try resolve(names: names, create: create)
        var seen = Set<PersistentIdentifier>()
        return try selections.compactMap { selection in
            let member: T
            if let id = selection.existingID {
                member = try activeRecord(id: id, or: missing)
            } else {
                guard let resolved = byName[selection.name.shoppingCanonicalName] else { return nil }
                member = resolved
            }
            return seen.insert(member.persistentModelID).inserted ? member : nil
        }
    }
}
