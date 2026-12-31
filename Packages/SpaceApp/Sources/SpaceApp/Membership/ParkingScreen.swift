import SpaceCore
import SpaceServices
import SpaceUI
import SwiftUI

/// Permits to leave a project in the space, and tickets for projects left without one.
struct ParkingScreen: View {
    let module: MembershipModule
    @State private var action = ActionRunner()
    @State private var isAdding = false
    @State private var extending: ParkingNotice?
    @State private var closing: ParkingNotice?

    var body: some View {
        LoadedContent(module.parking) { notices in
            List {
                ConfirmationSection(text: action.confirmation)
                if notices.isEmpty {
                    Section {
                        Text(
                            "You have no projects parked. A permit lets you leave a project in the space for up to 2 weeks."
                        )
                    }
                }
                ForEach(notices) { notice in section(notice) }
                Section { PrimaryButton("Get a parking permit") { isAdding = true } }
            }
            .readableWidth()
        }
        .navigationTitle("Project parking")
        .problemAlert($action.problem)
        .sheet(isPresented: $isAdding) {
            PermitForm(module: module, notice: nil) { finished("Your permit is ready.") }
        }
        .sheet(item: $extending) { notice in
            PermitForm(module: module, notice: notice) { finished("Your permit has a new end date.") }
        }
        .confirmationDialog(
            "Is this project gone from the space?",
            isPresented: Binding { closing != nil } set: { if !$0 { closing = nil } },
            titleVisibility: .visible, presenting: closing
        ) { notice in
            Button(notice.requiresAdminClearance ? "Yes, ask staff to close it" : "Yes, close the notice") {
                Task {
                    await action
                        .run(notice.requiresAdminClearance ? "Staff have been asked." : "The notice is closed.") {
                            try await module.service.close(notice)
                        }
                    await module.parking.load()
                }
            }
        }
    }

    private func finished(_ text: String) {
        Task {
            await action.run(text) {}
            await module.parking.load()
        }
    }

    private func section(_ notice: ParkingNotice) -> some View {
        Section {
            DetailRow(
                notice.description ?? "Project",
                lines: [
                    [notice.location, notice.locationDetail].compactMap(\.self).joined(separator: ", "),
                    "\(notice.status == .expired ? "Ended" : "Until"): \(DateText().moment(notice.expiresAt, now: Date()))",
                ]
            ) {
                if notice.noticeType == .ticket {
                    StatusLabel("Ticket: this project has no permit", symbol: "exclamationmark.triangle", tone: .soon)
                } else if notice.status == .expired {
                    StatusLabel("This permit has ended", symbol: "exclamationmark.triangle", tone: .soon)
                }
                if notice
                    .clearanceRequestedAt != nil { StatusLabel("Staff have been asked to close it", symbol: "clock") }
            }
            if notice.canExtend { Button("Change the end date") { extending = notice } }
            if notice.clearanceRequestedAt == nil { Button("The project is gone") { closing = notice } }
        }
        .disabled(action.isWorking)
    }
}

private struct PermitForm: View {
    let module: MembershipModule
    /// Nil for a new permit.
    let notice: ParkingNotice?
    let onDone: () -> Void
    @State private var project = ""
    @State private var place = ""
    @State private var until = Date().addingTimeInterval(7 * 86400)

    var body: some View {
        FormSheet(
            title: notice == nil ? "Parking permit" : "Change the end date",
            actionTitle: notice == nil ? "Get permit" : "Save the new date",
            canSend: notice != nil || ![project, place].contains { $0.trimmingCharacters(in: .whitespaces).isEmpty }
        ) {
            if let notice {
                try await module.service.extend(notice, until: until)
            } else {
                try await module.service.createPermit(description: project, location: place, until: until)
            }
        } onDone: { onDone() } fields: {
            if notice == nil {
                Section {
                    LabeledField("What is the project?", text: $project)
                    LabeledField("Where in the space is it?", text: $place)
                }
            }
            TitledSection(footnote: "Up to 2 weeks from today.") {
                DatePicker(
                    "Until", selection: $until,
                    in: Date() ... Date().addingTimeInterval(MemberService.longestPermit - 60),
                    displayedComponents: [.date]
                )
            }
        }
    }
}
