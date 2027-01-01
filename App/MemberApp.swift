import BackgroundTasks
import SpaceApp
import SpaceCore
import SwiftUI
import UIKit
import UserNotifications

@main
struct MemberApp: App {
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            switch delegate.model {
            case let .success(model):
                // Set here as well as in the build settings: on iOS 26 the system's own blue appeared instead.
                RootView(model: model).tint(Color("AccentColor"))
            case let .failure(error):
                ContentUnavailableView(
                    "This app is not set up correctly", systemImage: "wrench.and.screwdriver",
                    description: Text(String(describing: error))
                )
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { delegate.scheduleCheck() }
        }
        .backgroundTask(.appRefresh(AppDelegate.checkID)) {
            await delegate.scheduleCheck()
            await delegate.check()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, UIApplicationDelegate, @preconcurrency UNUserNotificationCenterDelegate {
    nonisolated static let checkID = "\(Bundle.main.bundleIdentifier ?? "app").refresh"

    let model = Result { try AppModel(config: SpaceConfig.bundled()) }

    func application(
        _: UIApplication,
        didFinishLaunchingWithOptions _: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        try? model.get().registerForPushIfWanted()
        return true
    }

    /// Asks the system for a check in about 30 minutes. It decides when, or whether, to run it.
    func scheduleCheck() {
        guard let model = try? model.get(), model.wantsBackgroundChecks else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.checkID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 30 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    func check() async {
        await (try? model.get())?.checkForChanges()
    }

    func application(_: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
        Task { await (try? model.get())?.didRegisterForPush(token: token) }
    }

    func userNotificationCenter(
        _: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard let path = response.notification.request.content.userInfo["path"] as? String else { return }
        try? model.get().open(notificationPath: path)
    }

    func userNotificationCenter(
        _: UNUserNotificationCenter,
        willPresent _: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }
}
