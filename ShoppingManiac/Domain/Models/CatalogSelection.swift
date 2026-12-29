import Foundation

nonisolated protocol CatalogItem: Identifiable, Hashable, Sendable where ID == String {
    var name: String { get }
}

/// A linked catalog record or a new name entered in an editor.
nonisolated struct CatalogSelection: Identifiable, Hashable, Sendable {
    let id: String
    let existingID: String?
    let name: String

    init(_ item: some CatalogItem) {
        self.init(id: item.id, name: item.name)
    }

    init(id: String? = nil, name: String) {
        self.id = id ?? UUID().uuidString
        existingID = id
        self.name = name
    }
}
