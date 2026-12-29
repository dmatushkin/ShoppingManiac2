import FactoryKit
import SwiftUI

@main
struct ShoppingManiacApp: App {
    private let startup = Container.shared.startup()

    var body: some Scene {
        WindowGroup {
            AppRootView(startup: startup)
        }
    }
}

struct AppRootView: View {
    let startup: AppStartup

    var body: some View {
        switch startup.state {
        case .ready(let dependencies):
            MainScreen(dependencies: dependencies)
                .onOpenURL { url in
                    Task { await dependencies.importFile(url) }
                }
        case .unavailable(let reason):
            ContentUnavailableView {
                Label("Can’t open shopping lists", systemImage: "externaldrive.badge.exclamationmark")
            } description: {
                Text("Your lists are unavailable. Check your storage and try again.")
                Text(reason)
            } actions: {
                Button("Retry", action: startup.retry)
            }
        }
    }
}
