import Foundation
import os
import SwiftData

actor ShoppingDataStore: ModelActor {
    nonisolated let modelContainer: ModelContainer
    nonisolated let modelExecutor: any ModelExecutor
    private(set) var operationContext: ModelContext
    nonisolated let writerState: OSAllocatedUnfairLock<WriterState>

    nonisolated struct WriterState {
        var contextID: ObjectIdentifier
        var needsCatalogCheck = true
    }

    init(modelContainer: ModelContainer) {
        let context = ModelContext(modelContainer)
        self.modelContainer = modelContainer
        modelExecutor = DefaultSerialModelExecutor(modelContext: context)
        operationContext = context
        writerState = OSAllocatedUnfairLock(initialState: WriterState(contextID: ObjectIdentifier(context)))
    }

    /// Keep the serial executor stable. A fresh context per operation prevents
    /// cached relationships from referencing objects removed by another writer.
    func beginOperation() {
        operationContext = ModelContext(modelContainer)
        let id = ObjectIdentifier(operationContext)
        writerState.withLock { $0.contextID = id }
    }

    /// Earlier versions may upload stale lookup keys after local migration.
    /// Check once on first access and after imports, never on every keystroke.
    func prepareCatalog() throws {
        beginOperation()
        let shouldCheck = writerState.withLock { state in
            defer { state.needsCatalogCheck = false }
            return state.needsCatalogCheck
        }
        guard shouldCheck else { return }
        do {
            try repairKeys(Good.self)
            try repairKeys(Category.self)
            try repairKeys(Store.self)
            if operationContext.hasChanges { try operationContext.save() }
        } catch {
            operationContext.rollback()
            writerState.withLock { $0.needsCatalogCheck = true }
            throw error
        }
    }

    private func repairKeys<T: CatalogRecord>(_ type: T.Type) throws {
        try operationContext.enumerate(FetchDescriptor<T>(), allowEscapingMutations: true) { record in
            let key = record.name.shoppingCanonicalName
            if record.canonicalName != key { record.canonicalName = key }
        }
    }

    /// Snapshot IDs are also SwiftUI row IDs, so key ordering must be deterministic.
    static func persistentIDString<T: PersistentModel>(_ model: T) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(model.persistentModelID) else {
            return String(describing: model.persistentModelID.id)
        }
        return data.base64EncodedString()
    }

    func record<T: PersistentModel>(id: String, or error: ShoppingError) throws -> T {
        if let data = Data(base64Encoded: id),
           let identifier = try? JSONDecoder().decode(PersistentIdentifier.self, from: data) {
            // A remote deletion can invalidate a snapshot while an editor is open.
            // model(for:) can return a fault that traps on its first property access.
            var descriptor = FetchDescriptor<T>(predicate: #Predicate { $0.persistentModelID == identifier })
            descriptor.fetchLimit = 1
            guard let model = try operationContext.fetch(descriptor).first else { throw error }
            return model
        }
        // Handle identifiers whose persistent representation couldn't be encoded.
        guard let model = try operationContext.fetch(FetchDescriptor<T>()).first(where: {
            Self.persistentIDString($0) == id
        }) else { throw error }
        return model
    }

    /// Keep a whole edit synchronous on this actor. Map new records to IDs only after saving.
    func write<T>(_ changes: () throws -> T) throws -> T {
        try prepareCatalog()
        do {
            let result = try changes()
            try operationContext.save()
            return result
        } catch {
            operationContext.rollback()
            throw error
        }
    }
}
