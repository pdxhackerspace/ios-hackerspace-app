import Foundation

/// Every way a request can fail, with wording a member can act on.
public enum APIError: Error, Equatable, Sendable {
    case offline
    case signInNeeded
    case notAllowed
    case notFound
    /// Someone or something changed it first.
    case conflict
    case invalid(message: String?, fields: [String: [String]])
    case rateLimited(retryAfter: Int?)
    case server(status: Int)
    case unreadable

    public var title: String {
        switch self {
        case .offline: "No connection"
        case .signInNeeded: "Please sign in again"
        case .notAllowed: "Your account cannot do this"
        case .notFound: "This is no longer here"
        case .conflict: "This has changed"
        case .invalid: "Some details need changing"
        case .rateLimited: "Too many requests"
        case .server, .unreadable: "The server had a problem"
        }
    }

    public var advice: String {
        switch self {
        case .offline: "Check your internet connection, then try again."
        case .signInNeeded: "Your sign-in has ended. Nothing was lost."
        case .notAllowed: "If you think it should, ask the people who run the space."
        case .notFound: "It may have been removed. Go back to see the current list."
        case .conflict: "Someone else changed it first. The latest version is now shown."
        case let .invalid(message, fields):
            fields.sorted { $0.key < $1.key }.flatMap(\.value).first ?? message ?? "Check what you entered."
        case let .rateLimited(seconds):
            "Wait \(max(1, ((seconds ?? 60) + 59) / 60)) minutes, then try again."
                .replacingOccurrences(of: "Wait 1 minutes", with: "Wait 1 minute")
        case .server, .unreadable: "This is not caused by anything you did. Try again in a few minutes."
        }
    }

    static func from(_ response: HTTPResponse) -> APIError {
        let envelope = try? JSONDecoder().decode(ErrorEnvelope.self, from: response.body)
        return switch response.status {
        case 401: .signInNeeded
        case 403: .notAllowed
        case 404, 410: .notFound
        case 409: .conflict
        case 400, 422:
            .invalid(message: envelope?.error.message, fields: envelope?.error.details?.fields ?? [:])
        case 429: .rateLimited(retryAfter: response.headers["retry-after"].flatMap(Int.init))
        default: .server(status: response.status)
        }
    }

    public static func wrap(_ error: Error) -> APIError {
        switch error {
        case let error as APIError: error
        case is DecodingError: .unreadable
        default: .offline
        }
    }
}

struct ErrorEnvelope: Decodable {
    struct Details: Decodable {
        let fields: [String: [String]]?
    }

    struct Body: Decodable {
        let code: String
        let message: String?
        let details: Details?

        private enum CodingKeys: String, CodingKey { case code, message, details }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            code = try values.decode(String.self, forKey: .code)
            message = try? values.decode(String.self, forKey: .message)
            details = try? values.decode(Details.self, forKey: .details)
        }
    }

    let error: Body
}
