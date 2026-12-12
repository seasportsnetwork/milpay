import SwiftUI

@main
struct MilPayApp: App {
    @State private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
                .tint(Color.brandLight)
                .preferredColorScheme(store.profile.appearance == .dark ? .dark : (store.profile.appearance == .light ? .light : nil))
        }
    }
}

struct ContentView: View {
    @Environment(AppStore.self) private var store
    @State private var tab = UserDefaults.standard.integer(forKey: "uiTestTab")

    var body: some View {
        TabView(selection: $tab) {
            CalculatorView()
                .tag(0)
                .tabItem { Label("Calculator", systemImage: "dollarsign.circle.fill") }
            CompareView()
                .tag(1)
                .tabItem { Label("Compare", systemImage: "chart.bar.xaxis") }
            PlannerView()
                .tag(2)
                .tabItem { Label("Planner", systemImage: "chart.line.uptrend.xyaxis") }
            TablesView()
                .tag(3)
                .tabItem { Label("Pay Charts", systemImage: "tablecells") }
        }
        .onChange(of: store.profile) { store.save() }
        .task {
            // Warm up the bundled BAH and place-search data off the main thread so first taps stay responsive.
            await Task.detached(priority: .userInitiated) {
                _ = BAHDatabase.shared
                _ = PlacesIndex.shared
            }.value
        }
    }
}
