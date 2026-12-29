import Foundation

nonisolated enum ShoppingError: LocalizedError, Equatable {
    case unableToGetShoppingList
    case unableToGetShoppingItem
    case unableToCreateGood
    case unableToGetGood
    case unableToCreateCategory
    case unableToGetCategory
    case unableToCreateStore
    case unableToGetStore
    case invalidShoppingItemName
    case duplicateName(String)
    case ambiguousName(String)
    case itemChanged
    case catalogNameChanged
    case categoryChanged
    case membershipChanged

    var errorDescription: String? {
        switch self {
        case .unableToGetShoppingList: "Unable to load shopping list."
        case .unableToGetShoppingItem: "Unable to load shopping item."
        case .unableToCreateGood: "Enter a good name."
        case .unableToGetGood: "Unable to load good."
        case .unableToCreateCategory: "Enter a category name."
        case .unableToGetCategory: "Unable to load category."
        case .unableToCreateStore: "Enter a store name."
        case .unableToGetStore: "Unable to load store."
        case .invalidShoppingItemName: "Shopping item name cannot be empty."
        case .duplicateName(let name): "“\(name)” already exists. Edit the existing entry or choose another name."
        case .ambiguousName(let name): "Several entries match “\(name)”. Select one from the suggestions or use a different name."
        case .itemChanged: "This item changed elsewhere. Close the editor and reopen the item to review the latest changes."
        case .catalogNameChanged: "This entry was renamed elsewhere. Reopen it to review the new name."
        case .categoryChanged: "This good changed categories elsewhere. Reopen it to review the current category."
        case .membershipChanged: "This list changed elsewhere. Reload to replace your unsaved list edits and keep the name you typed."
        }
    }
}
