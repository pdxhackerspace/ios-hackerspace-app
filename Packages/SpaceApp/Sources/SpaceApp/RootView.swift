import SpaceCore
import SpaceNetworking
import SpaceSignIn
import SpaceUI
import SwiftUI

public struct RootView: View {
    @Bindable private var model: AppModel

    public init(model: AppModel) {
        self.model = model
    }

    public var body: some View {
        TabView(selection: tabSelection) {
            Tab("Home", systemImage: "house", value: AppModel.Tab.home) {
                NavigationStack { HomeScreen() }
            }
            ForEach(model.modules, id: \.id) { module in
                Tab(module.title, systemImage: module.symbol, value: AppModel.Tab.feature(module.id)) {
                    NavigationStack(path: path(for: module.id)) {
                        module.screen().navigationDestination(for: Destination.self) { DestinationScreen($0) }
                    }
                }
            }
        }
        .environment(model)
        .environment(model.notifications)
        .onOpenURL { model.open($0) }
        .alert("Please sign in again", isPresented: $model.sessionEnded) {
            Button("Sign in") { Task { await model.signIn() } }
            Button("Not now", role: .cancel) {}
        } message: {
            Text("Your sign-in has ended. You can keep using the public parts of the app.")
        }
        .alert(
            "Sign-in did not finish",
            isPresented: Binding { model.signInProblem != nil } set: { if !$0 { model.signInProblem = nil } }
        ) {
            Button("Close", role: .cancel) {}
        } message: {
            Text(
                model.signInProblem == .refused
                    ? "The sign-in service did not accept this account. Ask the people who run the space for help."
                    : "The sign-in service could not be reached. Try again in a few minutes."
            )
        }
    }

    /// Changing tabs by hand starts that tab at its first screen.
    private var tabSelection: Binding<AppModel.Tab> {
        Binding { model.tab } set: { new in
            if new != model.tab { model.path = [] }
            model.tab = new
        }
    }

    private func path(for id: FeatureID) -> Binding<[Destination]> {
        Binding { model.tab == .feature(id) ? model.path : [] } set: { new in
            if model.tab == .feature(id) { model.path = new }
        }
    }
}

struct DestinationScreen: View {
    private let destination: Destination
    @Environment(AppModel.self) private var model

    init(_ destination: Destination) {
        self.destination = destination
    }

    var body: some View {
        switch (destination, model.module(destination.feature)) {
        case let (.event(id), module as EventsModule): EventScreen(id: id, module: module)
        case let (.printer(id), module as PrintersModule): PrinterScreen(id: id, module: module)
        case let (.messages, module as MembershipModule): MessagesScreen(module: module)
        case let (.parking, module as MembershipModule): ParkingScreen(module: module)
        default: ProblemView(.notFound)
        }
    }
}

/// Runs one action at a time, and reports how it went.
@MainActor @Observable
final class ActionRunner {
    private(set) var isWorking = false
    var problem: APIError?
    /// Said in place after an action succeeds.
    private(set) var confirmation: String?

    @discardableResult
    func run(_ confirmation: String, _ action: () async throws -> Void) async -> Bool {
        guard !isWorking else { return false }
        isWorking = true
        defer { isWorking = false }
        self.confirmation = nil
        do {
            try await action()
            self.confirmation = confirmation
            AccessibilityNotification.Announcement(confirmation).post()
            return true
        } catch {
            problem = APIError.wrap(error)
            return false
        }
    }
}

/// Where a screen says that an action worked.
struct ConfirmationSection: View {
    let text: String?

    var body: some View {
        if let text { Section { StatusLabel(text, symbol: "checkmark.circle.fill", tone: .good) } }
    }
}
