import Foundation

extension ShoppingListModel {
    private static let formatter: DateFormatter = {
        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .medium
        dateFormatter.timeStyle = .none
        return dateFormatter
    }()

    var title: String {
        name.isEmpty ? ShoppingListModel.formatter.string(from: date) : name
    }
}
