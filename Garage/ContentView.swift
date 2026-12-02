import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            TodayView()
                .tabItem {
                    Label("Today", systemImage: "scope")
                }

            WeekView()
                .tabItem {
                    Label("Week", systemImage: "calendar")
                }

            GymsView()
                .tabItem {
                    Label("Gyms", systemImage: "dumbbell.fill")
                }

            MoreView()
                .tabItem {
                    Label("More", systemImage: "ellipsis")
                }
        }
        .tint(GarageTheme.steelBright)
        .toolbarBackground(GarageTheme.charcoal.opacity(0.95), for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
    }
}

#Preview {
    ContentView()
        .modelContainer(try! GarageModelContainer.make(inMemory: true))
}
