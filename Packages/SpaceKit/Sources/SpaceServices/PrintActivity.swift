#if os(iOS)
    import ActivityKit
    import Foundation

    /// A running print on the Lock Screen. It counts to the printer's own estimate; the app updates
    /// it whenever it next checks.
    public struct PrintActivityAttributes: ActivityAttributes {
        public struct ContentState: Codable, Hashable, Sendable {
            public let status: String
            public let startedAt: Date
            public let finishesAt: Date

            public init?(_ job: PrintJob) {
                guard let startedAt = job.startedAt, let finishesAt = job.estimatedFinishAt, finishesAt > startedAt
                else { return nil }
                status = job.status.rawValue
                self.startedAt = startedAt
                self.finishesAt = finishesAt
            }
        }

        public let jobID: Int
        public let printerID: Int
        public let printerName: String

        public init(jobID: Int, printerID: Int, printerName: String) {
            self.jobID = jobID
            self.printerID = printerID
            self.printerName = printerName
        }
    }
#endif
