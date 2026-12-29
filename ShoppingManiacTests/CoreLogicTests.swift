import Foundation
import Testing
@testable import ShoppingManiac

@MainActor
struct CoreLogicTests {
    @Test("Case folding never turns a nonblank catalog name into an omitted link")
    func foldedLookupKeys() {
        #expect(" \u{301} ".shoppingCanonicalName != "")
        #expect(" \n ".shoppingCanonicalName.isEmpty)
        #expect(" ÍCE ".shoppingCanonicalName == "ice")
    }

    @Test("String.nilIfEmpty returns nil only for the empty string")
    func nilIfEmpty() {
        #expect("".nilIfEmpty == nil)
        #expect(" ".nilIfEmpty == " ")
        #expect("Milk".nilIfEmpty == "Milk")
    }

    @Test("ShoppingListModel title prefers non-empty name")
    func shoppingListTitleUsesName() {
        let date = Date(timeIntervalSince1970: 0)
        let list = ShoppingListModel(id: "1", name: "Weekend", date: date)

        #expect(list.title == "Weekend")
    }

    @Test("ShoppingListModel title falls back to formatted date")
    func shoppingListTitleUsesDateWhenNameIsEmpty() {
        let date = Date(timeIntervalSince1970: 0)
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        let list = ShoppingListModel(id: "1", name: "", date: date)

        #expect(list.title == formatter.string(from: date))
    }
}
