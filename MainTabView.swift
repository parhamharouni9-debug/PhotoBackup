import SwiftUI

enum MainTab: Hashable {
    case home
    case history
    case settings
}

struct MainTabView: View {
    @EnvironmentObject private var settings: SettingsStore
    @StateObject private var history = BackupHistoryStore()
    @State private var selection: MainTab = .home

    var body: some View {
        TabView(selection: $selection) {
            HomeView()
                .environmentObject(history)
                .environmentObject(settings)
                .tabItem {
                    Label("خانه", systemImage: "house.fill")
                }
                .tag(MainTab.home)

            HistoryView()
                .environmentObject(history)
                .tabItem {
                    Label("تاریخچه", systemImage: "clock.arrow.circlepath")
                }
                .tag(MainTab.history)

            SettingsView()
                .environmentObject(settings)
                .tabItem {
                    Label("تنظیمات", systemImage: "gearshape.fill")
                }
                .tag(MainTab.settings)
        }
        .tint(.blue)
    }
}
