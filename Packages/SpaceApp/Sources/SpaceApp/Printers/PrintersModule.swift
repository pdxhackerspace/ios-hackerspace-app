import SpaceCore
import SpaceNetworking
import SpaceServices
import SpaceUI
import SwiftUI

@MainActor
final class PrintersModule: FeatureModule {
    let id = FeatureID.printers
    let title = "Printers"
    let symbol = "printer"
    let service: PrintersService
    let printers: Loader<[Printer]>
    private let notifications: NotificationsModel

    init(service: PrintersService, notifications: NotificationsModel) {
        self.service = service
        self.notifications = notifications
        printers = Loader { await service.cachedPrinters() } fetch: { try await service.printers() }
    }

    func screen() -> AnyView { AnyView(PrintersScreen(module: self)) }

    /// The member's own prints that are running or waiting to be cleared.
    func homeCards() async throws -> [HomeCard] {
        let jobs = try await service.myJobs()
        await notifications.didLoad(jobs: jobs)
        await PrintActivity.update(with: jobs)
        return jobs.compactMap { job in
            guard let printer = job.printer else { return nil }
            let (urgency, title, detail): (Urgency, String, String)
            switch job.status {
            case .attention, .error:
                (urgency, title, detail) = (.actionNeeded, "Your print has a problem", "\(printer.name) needs someone.")
            case .finished, .cancelled:
                guard job.clearance == nil else { return nil }
                (urgency, title, detail) = (.soon, "Your print is ready to clear", "Take it off \(printer.name).")
            case .pending, .printing, .paused:
                (urgency, title) = (.information, "Your print is on \(printer.name)")
                detail = job.finishText ?? "In progress"
            case .unknown: return nil
            }
            return HomeCard(
                id: "print-\(job.id)", urgency: urgency, symbol: "printer", title: title, detail: detail,
                destination: .printer(printer.id)
            )
        }
    }
}

extension PrintJob {
    var finishText: String? {
        guard status.isActive, let finish = estimatedFinishAt else { return nil }
        return "Should finish: \(DateText().moment(finish, now: Date()))"
    }

    var statusText: String {
        switch status {
        case .pending: "Starting"
        case .printing: "Printing"
        case .paused: "Paused"
        case .attention: "Needs attention"
        case .error: "Stopped with a problem"
        case .finished: "Finished"
        case .cancelled: "Stopped before it finished"
        case .unknown: "Status not known"
        }
    }
}

struct PrinterSummaryLabel: View {
    let printer: Printer

    var body: some View {
        switch printer.summary {
        case .available: StatusLabel("Available", symbol: "checkmark.circle", tone: .good)
        case .busy: StatusLabel("In use", symbol: "clock")
        case .needsClearing: StatusLabel("Finished, needs clearing", symbol: "tray.and.arrow.up", tone: .soon)
        case .needsAttention: StatusLabel("Needs attention", symbol: "exclamationmark.triangle", tone: .actionNeeded)
        case .outOfService: StatusLabel("Out of service", symbol: "nosign")
        case .offline: StatusLabel("Offline", symbol: "powersleep")
        }
    }
}

struct PrintersScreen: View {
    let module: PrintersModule

    var body: some View {
        LoadedContent(module.printers) { printers in
            if printers.isEmpty {
                ContentUnavailableView(
                    "No printers", systemImage: "printer",
                    description: Text("Printers appear here once they are set up.")
                )
            } else {
                List(printers) { printer in
                    NavigationLink(value: Destination.printer(printer.id)) {
                        DetailRow(printer.name, lines: [printer.model, printer.job?.finishText]) {
                            PrinterSummaryLabel(printer: printer)
                        }
                    }
                }
                .readableWidth()
            }
        }
        .navigationTitle(module.title)
    }
}

struct PrinterScreen: View {
    let id: Int
    let module: PrintersModule
    @State private var action = ActionRunner()
    @State private var isClaiming = false
    @State private var isReleasing = false
    @State private var clearing: PrintJob?
    @State private var isReporting = false
    @State private var isFollowing = false

    var body: some View {
        LoadedContent(module.printers) { printers in
            if let printer = printers.first(where: { $0.id == id }) {
                List {
                    ConfirmationSection(text: action.confirmation)
                    Section {
                        PrinterSummaryLabel(printer: printer)
                        if let model = printer.model { LabeledFact("Model", model) }
                        if let place = printer.location { LabeledFact("Where", place) }
                        if let topics = printer.requiredTraining, !topics.isEmpty {
                            LabeledFact("Training needed", topics.formatted(.list(type: .and)))
                        }
                    }
                    if let job = printer.job { jobSection(job) }
                    Section { Button("Report a problem") { isReporting = true } }
                }
                .readableWidth()
                .navigationTitle(printer.name)
                .sheet(isPresented: $isReporting) {
                    ReportProblemForm(printer: printer, module: module) { finished("Your report was sent.") }
                }
            } else {
                ProblemView(.notFound)
            }
        }
        .problemAlert($action.problem)
        .sheet(item: $clearing) { job in
            ClearPrintForm(job: job, module: module) { finished("The print is cleared.") }
        }
    }

    private func finished(_ confirmation: String) {
        Task {
            await action.run(confirmation) {}
            await module.printers.load()
        }
    }

    private func change(_ confirmation: String, _ work: @escaping () async throws -> Void) {
        Task {
            await action.run(confirmation, work)
            // After a conflict too, so the screen shows what someone else did.
            await module.printers.load()
        }
    }

    private func jobSection(_ job: PrintJob) -> some View {
        TitledSection("On this printer") {
            LabeledFact("Print", job.displayName)
            LabeledFact("Status", job.statusText)
            if let percent = job.progressPercent, job.status.isActive {
                ProgressView(value: min(max(percent, 0), 100), total: 100) { Text("\(Int(percent)) percent done") }
            }
            if let text = job.finishText { Text(text) }
            LabeledFact(
                "Whose",
                job.owner?.displayName ?? (job.claimed ? "Claimed, name hidden" : "Nobody has claimed it")
            )
            actions(job)
        }
    }

    @ViewBuilder private func actions(_ job: PrintJob) -> some View {
        if job.actions.canClaim {
            PrimaryButton("Claim this print", isWorking: action.isWorking) { isClaiming = true }
                .confirmationDialog("Is this your print?", isPresented: $isClaiming, titleVisibility: .visible) {
                    Button("Claim it") { claim(job, isPrivate: false) }
                    Button("Claim it, and hide my name and file") { claim(job, isPrivate: true) }
                } message: {
                    Text("Other members will see that it is yours, unless you hide your name.")
                }
        }
        if job.actions.canClear, !job.status.isActive {
            Button("Clear this print") { clearing = job }.disabled(action.isWorking)
        }
        if let state = PrintActivityAttributes.ContentState(job), job.status == .printing, let printer = job.printer {
            Button(isFollowing ? "Shown on the Lock Screen" : "Show on the Lock Screen") {
                isFollowing = PrintActivity.start(job, on: printer, state: state)
            }
            .disabled(isFollowing)
            .onAppear { isFollowing = PrintActivity.isShowing(job.id) }
        }
        if job.actions.canReleaseClaim {
            Button("This is not my print") { isReleasing = true }
                .disabled(action.isWorking)
                .confirmationDialog("Remove your claim?", isPresented: $isReleasing, titleVisibility: .visible) {
                    Button("Remove my claim", role: .destructive) {
                        change("Your claim is removed.") { _ = try await module.service.releaseClaim(job) }
                    }
                } message: {
                    Text("The print will show as claimed by nobody. You can claim it again.")
                }
        }
    }

    private func claim(_ job: PrintJob, isPrivate: Bool) {
        change("This print is now yours.") { _ = try await module.service.claim(job, isPrivate: isPrivate) }
    }
}
