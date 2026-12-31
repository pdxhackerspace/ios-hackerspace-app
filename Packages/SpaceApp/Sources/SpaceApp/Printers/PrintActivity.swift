import ActivityKit
import Foundation
import SpaceServices

/// The member's running print on the Lock Screen, shown only when they ask for it.
@MainActor
enum PrintActivity {
    typealias State = PrintActivityAttributes.ContentState

    static func isShowing(_ jobID: Int) -> Bool {
        Activity<PrintActivityAttributes>.activities.contains { $0.attributes.jobID == jobID }
    }

    static func start(_ job: PrintJob, on printer: PrintJob.PrinterName, state: State) -> Bool {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return false }
        let attributes = PrintActivityAttributes(jobID: job.id, printerID: printer.id, printerName: printer.name)
        return (try? Activity.request(attributes: attributes, content: content(state))) != nil
    }

    static func update(with jobs: [PrintJob]) async {
        for activity in Activity<PrintActivityAttributes>.activities {
            guard let job = jobs.first(where: { $0.id == activity.attributes.jobID }) else { continue }
            if job.status.isActive, let state = State(job) {
                await activity.update(content(state))
            } else {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    static func endAll() async {
        for activity in Activity<PrintActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// Out of date once the estimate passes, because only the printer knows whether it really finished.
    private static func content(_ state: State) -> ActivityContent<State> {
        ActivityContent(state: state, staleDate: state.finishesAt)
    }
}
