nonisolated protocol ShoppingListExporting: Sendable {
    func exportList(listModel: ShoppingListModel) async throws -> ExportedList
    func exportBackup() async throws -> ExportedList
}
