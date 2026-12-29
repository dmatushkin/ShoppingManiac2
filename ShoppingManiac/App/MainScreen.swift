import SwiftUI

struct MainScreen: View {
    let dependencies: AppDependencies
    @Environment(\.scenePhase) private var scenePhase
    @State private var wasInBackground = false

    var body: some View {
        let store = dependencies.store
        let changes = dependencies.changes
        let toasts = dependencies.toasts
        TabView {
            ShoppingScreen(
                repository: store, catalog: store, exporter: dependencies.exporter,
                changes: changes, toasts: toasts
            )
            .tabItem { Label("Shopping", systemImage: "cart") }

            GoodsScreen(repository: store, changes: changes, toasts: toasts)
                .tabItem { Label("Goods", systemImage: "bag") }

            StoresScreen(repository: store, changes: changes, toasts: toasts)
                .tabItem { Label("Stores", systemImage: "storefront") }

            CategoriesScreen(repository: store, changes: changes, toasts: toasts)
                .tabItem { Label("Categories", systemImage: "folder") }

            NavigationStack {
                AboutScreen(exporter: dependencies.exporter, toasts: toasts)
            }
            .tabItem { Label("About", systemImage: "info.circle") }
        }
        .scrollContentBackground(.hidden)
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                wasInBackground = true
            } else if phase == .active, wasInBackground {
                wasInBackground = false
                dependencies.refreshAfterBackground()
            }
        }
        .toastOverlay(toasts)
    }
}

#Preview {
    if let persistence = try? PersistenceController(inMemory: true) {
        MainScreen(dependencies: AppDependencies(container: persistence.container))
    }
}
