import SwiftUI

struct LoadErrorView: View {
    let title: String
    let reason: String
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "exclamationmark.triangle")
        } description: {
            Text(reason)
        } actions: {
            Button("Retry", action: retry)
        }
    }
}
