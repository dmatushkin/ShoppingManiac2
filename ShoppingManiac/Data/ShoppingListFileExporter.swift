import Foundation

actor ShoppingListFileExporter: ShoppingListExporting {
    private let serializer: ShoppingListSerializer

    init(serializer: ShoppingListSerializer) {
        self.serializer = serializer
    }

    func exportList(listModel: ShoppingListModel) async throws -> ExportedList {
        let data = try await serializer.exportList(listModel: listModel)
        try Task.checkCancellation()
        return try ExportedList(data: data, format: .list)
    }

    func exportBackup() async throws -> ExportedList {
        let data = try await serializer.exportBackup()
        try Task.checkCancellation()
        return try ExportedList(data: data, format: .backup)
    }
}
