import SpaceServices
import SpaceUI
import SwiftUI

struct SettingsScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var isSigningOut = false

    var body: some View {
        NavigationStack {
            List {
                account
                if !model.notifications.available.isEmpty {
                    Section { NavigationLink("Notifications") { NotificationsScreen() } }
                }
                TitledSection("About this app") {
                    if model.config.environment != "production" {
                        LabeledFact("Connected to", model.config.environment)
                    }
                    LabeledFact("Version", version)
                    if let url = model.config.space.supportURL { WebLinkRow("Get help", url: url) }
                    NavigationLink("Licences") { LicencesScreen() }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    @ViewBuilder private var account: some View {
        if let member = model.member {
            TitledSection("Account") {
                LabeledFact("Signed in as", member.name)
                if let email = member.email { LabeledFact("Email", email) }
                Button("Sign out") { isSigningOut = true }
                    .confirmationDialog("Sign out?", isPresented: $isSigningOut, titleVisibility: .visible) {
                        Button("Sign out") {
                            Task {
                                await model.signOut()
                                dismiss()
                            }
                        }
                    } message: {
                        Text(
                            "Saved documents and reminders are removed from this device. You can sign in again at any time."
                        )
                    }
            }
        } else if model.config.identity != nil {
            TitledSection("Account") {
                Text("You are not signed in.")
                Button("Sign in") {
                    dismiss()
                    Task {
                        // The sign-in sheet needs this one to be gone first.
                        try? await Task.sleep(for: .milliseconds(600))
                        await model.signIn()
                    }
                }
            }
        }
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] ?? "") (\(info?["CFBundleVersion"] ?? ""))"
    }
}

struct NotificationsScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        let notifications = model.notifications
        List {
            if notifications.isBlocked {
                TitledSection(
                    footnote: "This device checks for news from time to time, so a notification can arrive late. Event reminders are always on time."
                ) {
                    Text(
                        "Notifications for this app are turned off in the Settings app. Nothing can be shown until they are on."
                    )
                    Button("Open the Settings app") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                }
            }
            Section {
                ForEach(NotificationCategory.allCases.filter(notifications.available.contains)) { category in
                    Toggle(isOn: Binding {
                        notifications.enabled.contains(category)
                    } set: { on in
                        Task {
                            await notifications.set(category, on: on)
                            model.registerForPushIfWanted()
                        }
                    }) {
                        DetailRow(category.title, lines: [category.explanation])
                    }
                }
            }
            if !notifications.enabled.isEmpty {
                Section { Button("Turn everything off") { Task { await notifications.turnEverythingOff() } } }
            }
        }
        .navigationTitle("Notifications")
        .task { await notifications.checkSystemSetting() }
    }
}

private extension NotificationCategory {
    var title: String {
        switch self {
        case .events: "Events you chose"
        case .prints: "Your 3D prints"
        case .announcements: "Announcements"
        }
    }

    var explanation: String {
        switch self {
        case .events: "1 hour before each event you asked to be reminded about, and if it moves or is cancelled."
        case .prints: "When a print you claimed finishes, stops or needs you."
        case .announcements: "When the space posts news for all members."
        }
    }
}

struct LicencesScreen: View {
    var body: some View {
        List {
            TitledSection("This app") { Text("Open source, under the MIT License.") }
            TitledSection("AppAuth for iOS and macOS") {
                Text("Copyright 2015 Google Inc. Used under the Apache License, Version 2.0.")
                if let url = URL(string: "https://www.apache.org/licenses/LICENSE-2.0") {
                    WebLinkRow("Read the Apache License", url: url)
                }
            }
        }
        .navigationTitle("Licences")
    }
}
