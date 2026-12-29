import Foundation
import Observation

@MainActor
@Observable
final class AboutModel {
    private let exporter: any ShoppingListExporting
    private let toasts: ToastCenter
    var dataToShare: ExportedList?
    private(set) var isLoading = false

    init(exporter: any ShoppingListExporting, toasts: ToastCenter) {
        self.exporter = exporter
        self.toasts = toasts
    }

    func makeBackup() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let backup = try await exporter.exportBackup()
            try Task.checkCancellation()
            dataToShare = backup
        } catch ShoppingListArchiveError.emptyBackup {
            toasts.showError(ShoppingListArchiveError.emptyBackup.localizedDescription)
        } catch is CancellationError {
        } catch {
            toasts.showError(error, fallback: "Unable to create backup")
        }
    }
}
