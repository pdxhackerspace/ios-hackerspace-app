import Foundation
import SpaceNetworking

public struct Person: Decodable, Sendable, Equatable, Identifiable {
    public let id: Int
    public let displayName: String
}

public struct PrintJob: Decodable, Identifiable, Sendable, Equatable {
    public enum Status: String, OpenEnum {
        case pending, printing, paused, attention, error, finished, cancelled, unknown

        public var isActive: Bool { [.pending, .printing, .paused, .attention, .error].contains(self) }
    }

    public struct Actions: Decodable, Sendable, Equatable {
        public let canClaim: Bool
        public let canReleaseClaim: Bool
        public let canClear: Bool
    }

    public struct Clearance: Decodable, Sendable, Equatable {
        public let clearedAt: Date
        public let outcome: String
    }

    public struct PrinterName: Decodable, Sendable, Equatable {
        public let id: Int
        public let name: String
    }

    public let id: Int
    public let status: Status
    public let filename: String?
    public let `private`: Bool
    public let progressPercent: Double?
    public let startedAt: Date?
    public let endedAt: Date?
    public let estimatedFinishAt: Date?
    public let claimed: Bool
    public let owner: Person?
    public let clearance: Clearance?
    public let actions: Actions
    public let printer: PrinterName?

    /// A name for the print that is safe to show when the print is private.
    public var displayName: String { filename ?? (`private` ? "Private print" : "Unnamed print") }
}

public struct Printer: Decodable, Identifiable, Sendable, Equatable {
    public let id: Int
    public let name: String
    public let model: String?
    public let location: String?
    public let status: String?
    public let outOfService: Bool
    public let requiredTraining: [String]?
    public let job: PrintJob?

    /// What someone walking up to it wants to know.
    public enum Summary: Equatable, Sendable {
        case available, busy, needsClearing, needsAttention, outOfService, offline
    }

    public var summary: Summary {
        if outOfService { return .outOfService }
        if let job {
            switch job.status {
            case .attention, .error: return .needsAttention
            case .pending, .printing, .paused: return .busy
            case .finished, .cancelled: return job.clearance == nil ? .needsClearing : .available
            case .unknown: break
            }
        }
        return ["offline", "unknown", nil].contains(status) ? .offline : .available
    }
}

public struct ClearOptions: Decodable, Sendable, Equatable {
    public struct Reason: Decodable, Sendable, Equatable, Identifiable {
        public let value: String
        public let label: String
        public var id: String { value }
    }

    public let failureReasons: [Reason]
    public let detailRequiredFor: [String]
}

public struct PrintersService: Sendable {
    private struct PrinterList: Decodable, Sendable { let printers: LossyArray<Printer> }
    private struct JobList: Decodable, Sendable { let jobs: LossyArray<PrintJob> }
    private struct JobBox: Decodable, Sendable { let job: PrintJob }

    struct ClearanceBody: Encodable {
        let outcome: String
        let failureReason: String?
        let failureDetail: String?
    }

    private struct ProblemBody: Encodable {
        let summary: String
        let details: String?
        let takeOutOfService: Bool
    }

    private let client: APIClient

    public init(client: APIClient) {
        self.client = client
    }

    public func printers() async throws -> [Printer] {
        try await client.get("/api/v1/printers", as: PrinterList.self).printers.elements
    }

    public func cachedPrinters() async -> Cached<[Printer]>? {
        guard let saved = await client.cached("/api/v1/printers", as: PrinterList.self) else { return nil }
        return Cached(value: saved.value.printers.elements, savedAt: saved.savedAt)
    }

    public func myJobs() async throws -> [PrintJob] {
        try await client.get("/api/v1/jobs", query: ["mine": "true", "limit": "20"], as: JobList.self).jobs.elements
    }

    public func clearOptions() async throws -> ClearOptions {
        try await client.get("/api/v1/clear_options")
    }

    public func claim(_ job: PrintJob, isPrivate: Bool) async throws -> PrintJob {
        try await client.send(
            .put, "/api/v1/jobs/\(job.id)/claim", body: ["private": isPrivate], as: JobBox.self
        ).job
    }

    public func releaseClaim(_ job: PrintJob) async throws -> PrintJob {
        try await client.send(.delete, "/api/v1/jobs/\(job.id)/claim", as: JobBox.self).job
    }

    /// `failure` is nil when the print worked.
    public func clear(_ job: PrintJob, failure: (reason: String, detail: String?)?) async throws -> PrintJob {
        let body = ClearanceBody(
            outcome: failure == nil ? "success" : "failed",
            failureReason: failure?.reason,
            failureDetail: failure?.detail?.nonEmpty
        )
        return try await client.send(.post, "/api/v1/jobs/\(job.id)/clearance", body: body, as: JobBox.self).job
    }

    public func reportProblem(
        printer: Printer,
        summary: String,
        details: String,
        takeOutOfService: Bool
    ) async throws {
        try await client.send(.post, "/api/v1/printers/\(printer.id)/problems", body: ProblemBody(
            summary: summary, details: details.nonEmpty, takeOutOfService: takeOutOfService
        ))
    }
}
