import Foundation
import Observation
import SwiftData

@Observable
@MainActor
final class AppStartup {
    enum State {
        case ready(AppDependencies)
        case unavailable(String)
    }

    private let openStore: () throws -> ModelContainer
    private(set) var state: State

    init(openStore: @escaping () throws -> ModelContainer) {
        self.openStore = openStore
        state = Self.open(openStore)
    }

    func retry() {
        guard case .unavailable = state else { return }
        state = Self.open(openStore)
    }

    private static func open(_ openStore: () throws -> ModelContainer) -> State {
        do {
            return .ready(AppDependencies(container: try openStore()))
        } catch {
            return .unavailable(error.localizedDescription)
        }
    }
}

@MainActor
struct AppDependencies {
    let store: ShoppingDataStore
    private let serializer: ShoppingListSerializer
    let exporter: ShoppingListFileExporter
    let changes: AppChanges
    let toasts = ToastCenter()

    init(container: ModelContainer) {
        store = ShoppingDataStore(modelContainer: container)
        changes = AppChanges(externalChanges: store.externalChanges())
        serializer = ShoppingListSerializer(repository: store)
        exporter = ShoppingListFileExporter(serializer: serializer)
    }

    /// A suspended app may miss store notifications. Recheck lookup keys
    /// before the next search as well as refreshing visible snapshots.
    func refreshAfterBackground() {
        store.invalidateCatalogKeys()
        changes.invalidateAll()
    }

    func importFile(_ url: URL) async {
        let type = url.pathExtension.lowercased()
        guard url.isFileURL, type == "smstorage" || type == "smbackup" else {
            toasts.showError("Unsupported file", detail: url.lastPathComponent)
            return
        }
        do {
            let data = try await Self.readFile(url)
            if type == "smstorage" {
                let list = try await serializer.importList(data: data)
                toasts.showSuccess("Shopping list imported", detail: list.title)
            } else {
                let lists = try await serializer.importBackup(data: data)
                toasts.showSuccess("Backup imported", detail: "\(lists.count) lists restored")
            }
            changes.send([.shoppingLists, .goods, .stores])
        } catch {
            toasts.showError(error, fallback: "Unable to import file")
        }
    }

    @concurrent
    private static func readFile(_ url: URL) async throws -> Data {
        try Data(contentsOf: url)
    }
}
