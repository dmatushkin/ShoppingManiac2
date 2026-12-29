import Foundation

/// Owns exactly one temporary file for as long as it is being shared.
nonisolated final class ExportedList: Identifiable, Sendable {
    enum Format: String {
        case list = "smstorage"
        case backup = "smbackup"
    }

    let url: URL
    var id: URL { url }

    init(data: Data, format: Format) throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ShoppingManiacExports", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        url = directory.appendingPathComponent(UUID().uuidString).appendingPathExtension(format.rawValue)
        try data.write(to: url, options: .atomic)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }
}
