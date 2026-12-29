import Foundation
import Testing
@testable import ShoppingManiac

@MainActor
struct ShoppingListFileExporterTests {
    @Test("An empty store produces no backup")
    func emptyStore() async throws {
        let dependencies = AppDependencies(container: try makeInMemoryContainer())
        await #expect(throws: ShoppingListArchiveError.emptyBackup) {
            try await dependencies.exporter.exportBackup()
        }
    }

    @Test("Outstanding files remain readable until their individual shares are released", arguments: [false, true])
    func independentShares(backup: Bool) async throws {
        let dependencies = AppDependencies(container: try makeInMemoryContainer())
        let list = try await dependencies.store.addShoppingList(name: "Weekend", date: Date())
        func export() async throws -> ExportedList {
            if backup { return try await dependencies.exporter.exportBackup() }
            return try await dependencies.exporter.exportList(listModel: list)
        }

        var first: ExportedList? = try await export()
        let firstURL = try #require(first?.url)
        let original = try Data(contentsOf: firstURL)
        var second: ExportedList? = try await export()
        let secondURL = try #require(second?.url)
        #expect(firstURL != secondURL)
        #expect(try Data(contentsOf: firstURL) == original)
        first = nil
        #expect(!FileManager.default.fileExists(atPath: firstURL.path))
        #expect(try !Data(contentsOf: secondURL).isEmpty)
        second = nil
        #expect(!FileManager.default.fileExists(atPath: secondURL.path))
    }
}
