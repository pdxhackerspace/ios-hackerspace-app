import SpaceServices
import SpaceUI
import SwiftUI

/// The frame every form shares: a cancel button, one named action, and nothing lost on failure.
struct FormSheet<Fields: View>: View {
    let title: String
    let actionTitle: String
    let canSend: Bool
    let send: () async throws -> Void
    let onDone: () -> Void
    @ViewBuilder let fields: Fields

    @State private var action = ActionRunner()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                fields
                Section {
                    PrimaryButton(actionTitle, isWorking: action.isWorking) {
                        Task {
                            guard await action.run("Sent", send) else { return }
                            dismiss()
                            onDone()
                        }
                    }
                    .disabled(!canSend)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .problemAlert($action.problem)
        }
        .interactiveDismissDisabled()
    }
}

struct ClearPrintForm: View {
    let job: PrintJob
    let module: PrintersModule
    let onDone: () -> Void

    @State private var worked: Bool?
    @State private var reason = ""
    @State private var detail = ""
    @State private var options: Loader<ClearOptions>

    init(job: PrintJob, module: PrintersModule, onDone: @escaping () -> Void) {
        self.job = job
        self.module = module
        self.onDone = onDone
        let service = module.service
        _options = State(initialValue: Loader { try await service.clearOptions() })
    }

    var body: some View {
        FormSheet(title: "Clear this print", actionTitle: "Clear it", canSend: isComplete) {
            let failure = worked == false ? (reason: reason, detail: Optional(detail)) : nil
            _ = try await module.service.clear(job, failure: failure)
        } onDone: { onDone() } fields: {
            Section { Text("Take \(job.displayName) off the printer first.") }
            TitledSection("Did the print work?") {
                Picker("Did the print work?", selection: $worked) {
                    Text("Yes, it worked").tag(Bool?.some(true))
                    Text("No, it failed").tag(Bool?.some(false))
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
            if worked == false {
                TitledSection("What went wrong?") {
                    if let options = options.value {
                        Picker("Reason", selection: $reason) {
                            ForEach(options.failureReasons) { Text($0.label).tag($0.value) }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    } else if let error = options.error {
                        ProblemView(error) { Task { await options.load() } }
                    }
                    if needsDetail { LabeledField("Describe what happened", text: $detail) }
                }
            }
        }
        .task { await options.load() }
    }

    private var needsDetail: Bool { options.value?.detailRequiredFor.contains(reason) ?? false }

    private var isComplete: Bool {
        switch worked {
        case true?: true
        case false?: !reason.isEmpty && (!needsDetail || !detail.trimmingCharacters(in: .whitespaces).isEmpty)
        case nil: false
        }
    }
}

struct ReportProblemForm: View {
    let printer: Printer
    let module: PrintersModule
    let onDone: () -> Void

    @State private var summary = ""
    @State private var details = ""
    @State private var stopUsing = false

    var body: some View {
        FormSheet(
            title: "Report a problem", actionTitle: "Send report",
            canSend: !summary.trimmingCharacters(in: .whitespaces).isEmpty && summary.count <= 200
        ) {
            try await module.service.reportProblem(
                printer: printer, summary: summary, details: details, takeOutOfService: stopUsing
            )
        } onDone: { onDone() } fields: {
            TitledSection(footnote: "Your name is on the report. Up to 200 characters for the first line.") {
                LabeledField("What is wrong?", text: $summary)
                LabeledField("More detail (optional)", text: $details)
            }
            if !printer.outOfService {
                TitledSection(
                    footnote: "This marks \(printer.name) as out of service for everyone until someone fixes it."
                ) {
                    Toggle("Nobody should use this printer", isOn: $stopUsing)
                }
            }
        }
    }
}
