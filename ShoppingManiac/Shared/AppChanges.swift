import Combine

/// Invalidate only the snapshots affected by a committed change.
@MainActor
final class AppChanges {
    enum Change: Hashable, CaseIterable {
        case shoppingLists, items, goods, categories, stores
    }

    private let changes = PassthroughSubject<Set<Change>, Never>()
    private var externalChanges: AnyCancellable?

    init(externalChanges: AnyPublisher<Void, Never>? = nil) {
        self.externalChanges = externalChanges?.sink { [weak self] in
            self?.invalidateAll()
        }
    }

    func invalidateAll() {
        send(Set(Change.allCases))
    }

    func send(_ affected: Set<Change>) {
        changes.send(affected)
    }

    func publisher(for change: Change) -> AnyPublisher<Void, Never> {
        changes.filter { $0.contains(change) }.map { _ in () }.eraseToAnyPublisher()
    }
}
