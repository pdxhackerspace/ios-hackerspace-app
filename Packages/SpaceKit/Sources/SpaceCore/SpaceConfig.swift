import Foundation

/// Everything the app needs to know about one hackerspace. Decoded from the brand's `space.json`.
public struct SpaceConfig: Decodable, Sendable, Equatable {
    public struct Space: Decodable, Sendable, Equatable {
        public let name: String
        public let about: String
        public let joinText: String?
        public let joinURL: URL?
        public let supportURL: URL?
    }

    public struct Identity: Decodable, Sendable, Equatable {
        public let issuer: URL
        public let clientID: String
        public let redirectURI: URL
        public let scopes: [String]
    }

    public struct Service: Decodable, Sendable, Equatable {
        public let kind: String
        public let baseURL: URL
        public let capabilities: Set<Capability>

        public func supports(_ capability: Capability) -> Bool {
            capabilities.contains(capability)
        }

        private enum CodingKeys: String, CodingKey { case kind, baseURL, capabilities }

        public init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            kind = try values.decode(String.self, forKey: .kind)
            baseURL = try values.decode(URL.self, forKey: .baseURL)
            capabilities = try Set(values.decode([Capability].self, forKey: .capabilities))
        }
    }

    public struct Link: Decodable, Sendable, Equatable, Identifiable {
        public enum Place: String, Decodable, Sendable { case documents, web }

        public let title: String
        public let detail: String?
        public let url: URL
        public let place: Place
        public let membersOnly: Bool?
        /// Opens outside the app, for addresses that belong to another app such as Slack.
        public let external: Bool?
        /// The link is left out once this feature is available in the app.
        public let replacedBy: FeatureID?

        public var id: String { url.absoluteString + title }
    }

    public let space: Space
    public let environment: String
    public let sampleData: Bool?
    public let identity: Identity?
    public let services: [String: Service]
    public let features: [FeatureID]
    public let links: [Link]

    public var usesSampleData: Bool { sampleData ?? false }

    public func service(_ id: ServiceID) -> Service? { services[id.rawValue] }

    public func supports(_ capability: Capability, on id: ServiceID) -> Bool {
        service(id)?.supports(capability) ?? false
    }

    /// Whether a feature has something to show this person. Anything unavailable is left out entirely.
    public func isAvailable(_ feature: FeatureID, signedIn: Bool) -> Bool {
        guard features.contains(feature) else { return false }
        switch feature {
        case .events:
            return supports(.publicEvents, on: .events) || (signedIn && supports(.memberTokens, on: .events))
        case .printers:
            return signedIn && supports(.memberTokens, on: .printers)
        case .membership:
            return signedIn && supports(.memberTokens, on: .membership)
        case .documents:
            return !links(in: .documents, signedIn: signedIn).isEmpty
                || (signedIn && supportsMember(.documents))
        case .controls:
            return false // No backend offers remote control yet. See docs/adding-a-service.md.
        }
    }

    /// A Member Zone feature that also needs the member's own token.
    public func supportsMember(_ capability: Capability) -> Bool {
        supports(.memberTokens, on: .membership) && supports(capability, on: .membership)
    }

    public func links(in place: Link.Place, signedIn: Bool) -> [Link] {
        links.filter { link in
            guard link.place == place else { return false }
            if link.membersOnly == true, !signedIn { return false }
            if let feature = link.replacedBy, isAvailable(feature, signedIn: signedIn) { return false }
            return true
        }
    }
}

public enum FeatureID: String, Codable, Sendable, CaseIterable {
    case events, printers, documents, membership, controls
}

public enum ServiceID: String, Sendable, CaseIterable {
    case membership, events, printers
}

/// What a deployed backend supports. Each name is explained in docs/adding-a-service.md.
public enum Capability: String, Decodable, Sendable {
    /// Accepts access tokens issued by the identity provider. Every signed-in feature needs it.
    case memberTokens = "member-tokens"
    case publicEvents = "public-events"
    case rsvp
    case membership, parking, documents, announcements, messages, push
}

public enum SpaceConfigError: Error, Equatable, CustomStringConvertible {
    case missingFile(String)
    case unreadable(String)
    case insecureURL(String)
    case unknownService(String)

    public var description: String {
        switch self {
        case let .missingFile(name): "The app has no \(name).json."
        case let .unreadable(reason): "space.json could not be read: \(reason)"
        case let .insecureURL(url): "space.json has an address that is not HTTPS: \(url)"
        case let .unknownService(name): "space.json has a service the app does not know: \(name)"
        }
    }
}

public extension SpaceConfig {
    /// The config named in the bundle's Info.plist, from the brand folder.
    static func bundled(in bundle: Bundle = .main) throws -> SpaceConfig {
        let name = bundle.object(forInfoDictionaryKey: "SpaceConfig") as? String ?? "space"
        guard let url = bundle.url(forResource: name, withExtension: "json") else {
            throw SpaceConfigError.missingFile(name)
        }
        return try decode(Data(contentsOf: url))
    }

    static func decode(_ data: Data) throws -> SpaceConfig {
        let config: SpaceConfig
        do {
            config = try JSONDecoder().decode(SpaceConfig.self, from: data)
        } catch {
            throw SpaceConfigError.unreadable(String(describing: error))
        }
        try config.validate()
        return config
    }

    private func validate() throws {
        for name in services.keys where ServiceID(rawValue: name) == nil {
            throw SpaceConfigError.unknownService(name)
        }
        var urls = services.values.map(\.baseURL) + links.map(\.url)
        urls += [identity?.issuer, space.joinURL, space.supportURL].compactMap(\.self)
        for url in urls where url.scheme != "https" {
            throw SpaceConfigError.insecureURL(url.absoluteString)
        }
    }
}
