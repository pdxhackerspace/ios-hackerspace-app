import Foundation
import Observation
import SpaceNetworking

/// Loads one thing for a screen: the saved copy first, then a fresh one. Existing content stays
/// on screen while loading and after a failure.
@MainActor @Observable
public final class Loader<Value: Sendable> {
    public private(set) var value: Value?
    public private(set) var savedAt: Date?
    public private(set) var error: APIError?
    public private(set) var isLoading = false

    private let cached: @Sendable () async -> Cached<Value>?
    private let fetch: @Sendable () async throws -> Value

    public init(
        cached: @escaping @Sendable () async -> Cached<Value>? = { nil },
        fetch: @escaping @Sendable () async throws -> Value
    ) {
        self.cached = cached
        self.fetch = fetch
    }

    public func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        if value == nil, let saved = await cached() {
            value = saved.value
            savedAt = saved.savedAt
        }
        do {
            value = try await fetch()
            savedAt = Date()
            error = nil
        } catch is CancellationError {
            // The screen went away. Nothing to report.
        } catch {
            self.error = APIError.wrap(error)
        }
    }
}
