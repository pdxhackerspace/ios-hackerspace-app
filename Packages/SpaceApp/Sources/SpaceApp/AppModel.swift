import Observation
import os
import SpaceAuth
import SpaceCore
import SpaceNetworking
import SpaceServices
import SpaceSignIn
import SpaceUI
import SwiftUI
import UIKit

/// One part of the app: a tab, and what it has to say on Home.
@MainActor
protocol FeatureModule: AnyObject, Sendable {
    var id: FeatureID { get }
    var title: String { get }
    var symbol: String { get }
    func screen() -> AnyView
    func homeCards() async throws -> [HomeCard]
}

/// Who is using the app, which features they have, and where they are in it.
@MainActor @Observable
public final class AppModel {
    enum Tab: Hashable { case home, feature(FeatureID) }

    public let config: SpaceConfig
    private(set) var member: MemberIdentity?
    private(set) var modules: [any FeatureModule] = []
    private(set) var home: Loader<HomeContent>
    let notifications: NotificationsModel

    var tab = Tab.home
    var path: [Destination] = []
    var signInProblem: SignInError?
    private(set) var isSigningIn = false
    /// True after the identity provider ended the session, until the member responds.
    var sessionEnded = false

    private static let deviceKey = "pushDevice"
    private let transport: any HTTPTransport
    private let store: any SessionStore
    private let cache: ResponseCache?
    private let signInFlow = SignIn()
    private var tokens: SessionTokens?
    private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "app", category: "session")

    public init(config: SpaceConfig) {
        self.config = config
        transport = config.usesSampleData ? SampleBackend() : URLSessionTransport()
        cache = config.usesSampleData ? nil : ResponseCache(name: config.environment)
        store = KeychainSessionStore(service: "\(Bundle.main.bundleIdentifier ?? "app").\(config.environment)")
        notifications = NotificationsModel()
        home = Loader { HomeContent(cards: [], unchecked: []) }
        if !config.usesSampleData, let session = try? store.load() { begin(session) }
        rebuild()
    }

    var isSignedIn: Bool { member != nil }

    // MARK: Session

    func signIn() async {
        guard !isSigningIn else { return }
        sessionEnded = false
        if config.usesSampleData {
            member = MemberIdentity(subject: "sample", name: "Sample Member", email: "member@example.org")
            rebuild()
            return
        }
        guard let identity = config.identity, let presenter = UIApplication.shared.topViewController else {
            signInProblem = .unavailable
            return
        }
        isSigningIn = true
        defer { isSigningIn = false }
        do {
            let session = try await signInFlow.run(identity, from: presenter)
            try store.save(session)
            await cache?.removeAll()
            begin(session)
            rebuild()
        } catch SignInError.cancelled {
            // They chose to stop.
        } catch {
            log.error("Sign-in failed: \(String(describing: error), privacy: .private)")
            signInProblem = error as? SignInError ?? .unavailable
        }
    }

    func signOut() async {
        if let device = UserDefaults.standard.string(forKey: Self.deviceKey) {
            try? await member(service: MemberService.self)?.forgetDevice(token: device)
            UserDefaults.standard.removeObject(forKey: Self.deviceKey)
        }
        await tokens?.signOut()
        await forgetMember()
    }

    private func begin(_ session: Session) {
        member = session.member
        tokens = SessionTokens(session: session, store: store, transport: transport) { [weak self] in
            await self?.sessionDidEnd()
        }
    }

    private func sessionDidEnd() async {
        await forgetMember()
        sessionEnded = true
    }

    private func forgetMember() async {
        tokens = nil
        member = nil
        await cache?.removeAll()
        SavedDocuments.removeAll()
        notifications.forgetMember()
        await PrintActivity.endAll()
        path = []
        tab = .home
        rebuild()
    }

    // MARK: Services

    private func client(for id: ServiceID) -> APIClient? {
        guard let service = config.service(id) else { return nil }
        let sendsToken = isSignedIn && service.supports(.memberTokens)
        return APIClient(
            baseURL: service.baseURL, transport: transport, tokens: sendsToken ? tokens : nil, cache: cache
        )
    }

    private func member(service _: MemberService.Type) -> MemberService? {
        guard isSignedIn, config.supports(.memberTokens, on: .membership) else { return nil }
        return client(for: .membership).map(MemberService.init)
    }

    /// Makes the features this person has, in the order the space listed them.
    private func rebuild() {
        let memberService = member(service: MemberService.self)
        modules = config.features.filter { config.isAvailable($0, signedIn: isSignedIn) }.compactMap { id in
            switch id {
            case .events:
                let source: EventsService.Source =
                    isSignedIn && config.supports(.memberTokens, on: .events) ? .member : .publicFeed
                return client(for: .events).map {
                    EventsModule(
                        service: EventsService(client: $0, source: source),
                        canRSVP: source == .member && config.supports(.rsvp, on: .events),
                        notifications: notifications
                    )
                }
            case .printers:
                return client(for: .printers).map {
                    PrintersModule(service: PrintersService(client: $0), notifications: notifications)
                }
            case .membership:
                return memberService.map {
                    MembershipModule(service: $0, config: config, notifications: notifications)
                }
            case .documents:
                return DocumentsModule(
                    links: config.links(in: .documents, signedIn: isSignedIn),
                    service: config.supportsMember(.documents) ? memberService : nil
                )
            case .controls:
                return nil
            }
        }
        notifications.available = Set(NotificationCategory.allCases.filter { category in
            switch category {
            case .events: module(.events) != nil
            case .prints: module(.printers) != nil
            case .announcements: module(.membership) != nil && config.supportsMember(.announcements)
            }
        })
        let modules = modules
        home = Loader { await HomeContent.gather(from: modules) }
    }

    func module(_ id: FeatureID) -> (any FeatureModule)? { modules.first { $0.id == id } }

    // MARK: Going places

    func open(_ destination: Destination) {
        guard module(destination.feature) != nil else { return }
        tab = .feature(destination.feature)
        if case .tab = destination { path = [] } else { path = [destination] }
    }

    public func open(_ url: URL) {
        if let destination = Destination(url: url) { open(destination) }
    }

    public func open(notificationPath: String) {
        if let destination = Destination(path: notificationPath) { open(destination) }
    }

    // MARK: Background

    /// Checks for changes the member asked to hear about. Every feature reports to
    /// `notifications` as it loads, so loading Home is the whole check.
    public func checkForChanges() async {
        await home.load()
    }

    public var wantsBackgroundChecks: Bool { !notifications.enabled.isEmpty }

    /// Registers for push only when the hub can send it and the member asked for something.
    public func registerForPushIfWanted() {
        guard member(service: MemberService.self) != nil, config.supportsMember(.push), wantsBackgroundChecks
        else { return }
        UIApplication.shared.registerForRemoteNotifications()
    }

    public func didRegisterForPush(token: Data) async {
        #if DEBUG
            let sandbox = true
        #else
            let sandbox = false
        #endif
        let text = token.map { String(format: "%02x", $0) }.joined()
        guard let service = member(service: MemberService.self),
              await (try? service.registerDevice(token: text, sandbox: sandbox)) != nil
        else { return }
        // Kept so that signing out can stop pushes to this device.
        UserDefaults.standard.set(text, forKey: Self.deviceKey)
    }
}

private extension UIApplication {
    var topViewController: UIViewController? {
        let scenes = connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = (scenes.first { $0.activationState == .foregroundActive } ?? scenes.first)?.keyWindow
        var top = window?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }
}
