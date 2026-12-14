import SwiftUI
import UserNotifications

@main
struct TeplyyHvostApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store = AppStore.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = Theme.cardUI
        appearance.shadowColor = Theme.lineUI
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .task { store.rescheduleReminders() }
        }
        .onChange(of: scenePhase) { _, phase in
            // При каждом возвращении в приложение окно напоминаний пересобирается заново.
            if phase == .active { store.rescheduleReminders() }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    // Делегат центра уведомлений хранится слабо, поэтому держим его здесь.
    private let notificationDelegate = NotificationDelegate()

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = notificationDelegate
        NotificationManager.shared.registerCategories()
        return true
    }
}

struct RootView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        @Bindable var store = store

        TabView(selection: $store.selectedTab) {
            HomeView()
                .tabItem { Label(AppTab.home.title, systemImage: AppTab.home.icon) }
                .tag(AppTab.home)
            MedsView()
                .tabItem { Label(AppTab.meds.title, systemImage: AppTab.meds.icon) }
                .tag(AppTab.meds)
            DiaryView()
                .tabItem { Label(AppTab.diary.title, systemImage: AppTab.diary.icon) }
                .tag(AppTab.diary)
            InfoView()
                .tabItem { Label(AppTab.info.title, systemImage: AppTab.info.icon) }
                .tag(AppTab.info)
            SettingsView()
                .tabItem { Label(AppTab.settings.title, systemImage: AppTab.settings.icon) }
                .tag(AppTab.settings)
        }
        .tint(Theme.sage)
    }
}
