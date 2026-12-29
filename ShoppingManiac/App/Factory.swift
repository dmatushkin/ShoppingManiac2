import FactoryKit

extension Container {
    @MainActor
    var startup: Factory<AppStartup> {
        self {
            AppStartup {
                // Xcode also launches the app as the unit-test host, without UI test arguments.
                let context = FactoryContext.current
                let inMemory = context.isTest || context.arguments.contains("-UITestInMemoryStore")
                return try PersistenceController(inMemory: inMemory).container
            }
        }.singleton
    }
}
