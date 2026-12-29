import Combine
import CoreData
import Foundation
import os
import SwiftData

extension ShoppingDataStore {
    nonisolated func invalidateCatalogKeys() {
        writerState.withLock { $0.needsCatalogCheck = true }
    }

    /// Our own commits already invalidate the affected sections. Other contexts
    /// and CloudKit imports may have changed any cached snapshot.
    nonisolated func externalChanges(center: NotificationCenter = .default) -> AnyPublisher<Void, Never> {
        let urls = Set(modelContainer.configurations.filter { !$0.isStoredInMemoryOnly }.map { $0.url.standardizedFileURL })
        let saves = center.publisher(for: ModelContext.didSave)
            .filter { [modelContainer, writerState] notification in
                guard let context = notification.object as? ModelContext else { return false }
                guard ObjectIdentifier(context) != writerState.withLock({ $0.contextID }) else { return false }
                return context.container === modelContainer || context.container.configurations.contains {
                    !$0.isStoredInMemoryOnly && urls.contains($0.url.standardizedFileURL)
                }
            }
            .map { [self] _ in invalidateCatalogKeys() }
        // A write can arrive before the next UI refresh. Flag stale keys
        // synchronously and coalesce only the presentation work.
        let imports = CloudImportProgress.changes(in: urls, center: center)
            .handleEvents(receiveOutput: { [self] in invalidateCatalogKeys() })
            .throttle(for: .milliseconds(250), scheduler: DispatchQueue.main, latest: true)
        return saves.merge(with: imports)
            .receive(on: DispatchQueue.main)
            .eraseToAnyPublisher()
    }
}

/// Only Core Data can construct its events. These fields describe the
/// lifecycle independently of any account, error, or record data.
nonisolated protocol CloudKitEvent {
    var identifier: UUID { get }
    var type: NSPersistentCloudKitContainer.EventType { get }
    var endDate: Date? { get }
}

extension NSPersistentCloudKitContainer.Event: CloudKitEvent {}

/// A remote-change notification also fires for local writes and mirroring
/// metadata. Only use it to display committed batches during an import.
nonisolated struct CloudImportProgress {
    enum Event {
        case started(UUID)
        case committed
        case finished(UUID)
    }

    private var active = Set<UUID>()
    private(set) var shouldRefresh = false

    mutating func receive(_ event: Event) {
        switch event {
        case .started(let id):
            active.insert(id)
            shouldRefresh = false
        case .committed:
            shouldRefresh = !active.isEmpty
        case .finished(let id):
            // The start can predate our observer. Even a failed import can commit batches.
            active.remove(id)
            shouldRefresh = true
        }
    }

    static func changes(in urls: Set<URL>, center: NotificationCenter) -> AnyPublisher<Void, Never> {
        guard !urls.isEmpty else { return Empty().eraseToAnyPublisher() }
        let imports = center.publisher(for: NSPersistentCloudKitContainer.eventChangedNotification)
            .compactMap { notification -> Event? in
                let key = NSPersistentCloudKitContainer.eventNotificationUserInfoKey
                guard let event = notification.userInfo?[key] as? any CloudKitEvent,
                      event.type == .import else { return nil }
                if let container = notification.object as? NSPersistentCloudKitContainer {
                    let stores = container.persistentStoreCoordinator.persistentStores
                    guard stores.contains(where: { store in
                        guard let url = store.url else { return false }
                        return urls.contains(url.standardizedFileURL)
                    }) else { return nil }
                }
                return event.endDate == nil ? .started(event.identifier) : .finished(event.identifier)
            }
        let commits = center.publisher(for: .NSPersistentStoreRemoteChange)
            .compactMap { notification -> Event? in
                guard let url = notification.userInfo?[NSPersistentStoreURLKey] as? URL,
                      urls.contains(url.standardizedFileURL) else { return nil }
                return .committed
            }
        return imports.merge(with: commits)
            .scan(CloudImportProgress()) { progress, event in
                var next = progress
                next.receive(event)
                return next
            }
            .filter(\.shouldRefresh)
            .map { _ in () }
            .eraseToAnyPublisher()
    }
}
