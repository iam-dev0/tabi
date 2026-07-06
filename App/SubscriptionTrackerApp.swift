import SwiftUI
import SwiftData

@main
struct SubscriptionTrackerApp: App {
    @StateObject private var settings = AppSettings()
    private let container: ModelContainer

    init() {
        let schema = Schema([Subscription.self])

        // Primary attempt: CloudKit-backed automatic sync.
        let cloudConfig = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: false,
            cloudKitDatabase: .automatic
        )

        if let cloudContainer = try? ModelContainer(for: schema, configurations: [cloudConfig]) {
            container = cloudContainer
            return
        }

        // Secondary attempt: local on-disk store without CloudKit.
        let localConfig = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: false,
            cloudKitDatabase: .none
        )

        if let localContainer = try? ModelContainer(for: schema, configurations: [localConfig]) {
            container = localContainer
            return
        }

        // Final fallback: in-memory store so the app still launches.
        let memoryConfig = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: true
        )

        do {
            container = try ModelContainer(for: schema, configurations: [memoryConfig])
        } catch {
            fatalError("Failed to create ModelContainer: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
                .tint(Theme.accent)
                .task {
                    #if DEBUG
                    if SampleData.isRequested {
                        SampleData.seedIfNeeded(container.mainContext)
                        settings.hasOnboarded = true
                    }
                    #endif
                }
        }
        .modelContainer(container)
    }
}
