// AppAuth predates Sendable. Its configuration object is immutable and its callbacks run on the main queue.
@preconcurrency import AppAuth
import SpaceAuth
import SpaceCore
import UIKit

public enum SignInError: Error, Equatable {
    /// The member closed the sheet. Not a problem, so nothing is shown.
    case cancelled
    case unavailable
    case refused
}

/// Runs the browser part of sign-in with AppAuth, which handles discovery, PKCE, state, nonce and
/// checking the ID token.
@MainActor
public final class SignIn {
    private var flow: (any OIDExternalUserAgentSession)?

    public init() {}

    public func run(_ identity: SpaceConfig.Identity, from presenter: UIViewController) async throws -> Session {
        let provider = try await discover(identity.issuer)
        let request = OIDAuthorizationRequest(
            configuration: provider,
            clientId: identity.clientID,
            scopes: identity.scopes,
            redirectURL: identity.redirectURI,
            responseType: OIDResponseTypeCode,
            additionalParameters: nil
        )
        guard let agent = OIDExternalUserAgentIOS(presenting: presenter, prefersEphemeralSession: true) else {
            throw SignInError.unavailable
        }
        return try await withCheckedThrowingContinuation { continuation in
            flow = OIDAuthState.authState(byPresenting: request, externalUserAgent: agent) { state, error in
                continuation.resume(with: Result { try Self.session(from: state, error) })
            }
        }
    }

    private func discover(_ issuer: URL) async throws -> OIDServiceConfiguration {
        try await withCheckedThrowingContinuation { continuation in
            OIDAuthorizationService.discoverConfiguration(forIssuer: issuer) { found, _ in
                if let found {
                    continuation.resume(returning: found)
                } else {
                    continuation.resume(throwing: SignInError.unavailable)
                }
            }
        }
    }

    private nonisolated static func session(from state: OIDAuthState?, _ error: Error?) throws -> Session {
        if let error = error as NSError? {
            let closed = error.domain == OIDGeneralErrorDomain
                && [OIDErrorCode.userCanceledAuthorizationFlow, .programCanceledAuthorizationFlow]
                .contains { $0.rawValue == error.code }
            if closed { throw SignInError.cancelled }
            throw error.domain == OIDGeneralErrorDomain ? SignInError.unavailable : SignInError.refused
        }
        guard let answer = state?.lastTokenResponse, let access = answer.accessToken,
              let raw = answer.idToken, let idToken = OIDIDToken(idTokenString: raw)
        else { throw SignInError.refused }

        let provider = answer.request.configuration
        return Session(
            accessToken: access,
            refreshToken: answer.refreshToken,
            expiresAt: answer.accessTokenExpirationDate ?? Date().addingTimeInterval(300),
            member: MemberIdentity(claims: idToken.claims as? [String: Any] ?? [:], subject: idToken.subject),
            clientID: answer.request.clientID,
            tokenEndpoint: provider.tokenEndpoint,
            revocationEndpoint: (provider.discoveryDocument?.discoveryDictionary["revocation_endpoint"] as? String)
                .flatMap(URL.init(string:))
        )
    }
}
