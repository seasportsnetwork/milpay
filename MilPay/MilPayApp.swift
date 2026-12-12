import SwiftUI

@main
struct MilPayApp: App {
    @State private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
                .tint(Color.brandLight)
        }
    }
}

struct ContentView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        TabView {
            PayView()
                .tabItem { Label("My Pay", systemImage: "dollarsign.circle.fill") }
            CompareView()
                .tabItem { Label("Compare", systemImage: "chart.bar.xaxis") }
            TablesView()
                .tabItem { Label("Pay Tables", systemImage: "tablecells") }
            ProfileView()
                .tabItem { Label("Profile", systemImage: "person.crop.circle") }
        }
        .onChange(of: store.profile) { store.save() }
    }
}
