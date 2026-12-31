import SpaceCore
import SpaceServices
import SpaceUI
import SwiftUI

struct MessagesScreen: View {
    let module: MembershipModule
    @State private var isWriting = false
    @State private var action = ActionRunner()

    var body: some View {
        LoadedContent(module.messages) { messages in
            List {
                ConfirmationSection(text: action.confirmation)
                Section {
                    if messages.isEmpty { Text("You have no messages. Messages sent to you appear here.") }
                    ForEach(messages) { message in
                        NavigationLink {
                            MessageScreen(message: message, module: module)
                        } label: {
                            DetailRow(message.subject, lines: [
                                "From \(message.sender.name)", DateText().moment(message.sentAt, now: Date()),
                            ]) {
                                if message.readAt == nil { StatusLabel("Not read yet", symbol: "envelope.badge") }
                            }
                        }
                    }
                }
            }
            .readableWidth()
        }
        .navigationTitle("Messages")
        .toolbar { Button("Write a message", systemImage: "square.and.pencil") { isWriting = true } }
        .sheet(isPresented: $isWriting) {
            NewMessageForm(module: module) { Task { await action.run("Your message was sent.") {} } }
        }
    }
}

struct MessageScreen: View {
    let message: Message
    let module: MembershipModule
    @State private var isReplying = false
    @State private var action = ActionRunner()

    var body: some View {
        List {
            ConfirmationSection(text: action.confirmation)
            Section {
                Text(message.subject).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                LabeledFact("From", message.sender.name)
                LabeledFact("Sent", DateText().moment(message.sentAt, now: Date()))
            }
            Section { Text(message.body).textSelection(.enabled) }
            Section { PrimaryButton("Reply") { isReplying = true } }
        }
        .readableWidth()
        .navigationTitle("Message")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard message.readAt == nil, await (try? module.service.markRead(message)) != nil else { return }
            await module.messages.load()
        }
        .sheet(isPresented: $isReplying) {
            ReplyForm(message: message, module: module) { Task { await action.run("Your reply was sent.") {} } }
        }
    }
}

private struct ReplyForm: View {
    let message: Message
    let module: MembershipModule
    let onDone: () -> Void
    @State private var text = ""

    var body: some View {
        FormSheet(
            title: "Reply to \(message.sender.name)", actionTitle: "Send reply",
            canSend: !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        ) {
            try await module.service.reply(to: message, body: text)
        } onDone: { onDone() } fields: {
            Section { LabeledField("Your reply", text: $text, lines: 5) }
        }
    }
}

private struct NewMessageForm: View {
    let module: MembershipModule
    let onDone: () -> Void
    @State private var contact: Contact?
    @State private var subject = ""
    @State private var text = ""
    @State private var contacts: Loader<[Contact]>

    init(module: MembershipModule, onDone: @escaping () -> Void) {
        self.module = module
        self.onDone = onDone
        let service = module.service
        _contacts = State(initialValue: Loader { try await service.contacts() })
    }

    var body: some View {
        FormSheet(
            title: "Write a message", actionTitle: "Send message",
            canSend: contact != nil && ![subject, text].contains {
                $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
        ) {
            guard let contact else { return }
            try await module.service.send(to: contact, subject: subject, body: text)
        } onDone: { onDone() } fields: {
            TitledSection("Who is it for?") {
                if let list = contacts.value {
                    ForEach(list) { item in ContactChoice(item: item, choice: $contact) }
                } else if let error = contacts.error {
                    ProblemView(error) { Task { await contacts.load() } }
                }
            }
            TitledSection("Your message") {
                LabeledField("What is it about?", text: $subject)
                LabeledField("Message", text: $text, lines: 5)
            }
        }
        .task { await contacts.load() }
    }
}

/// One row of a single choice. A picker drops the labels of rows that hold more than plain text.
private struct ContactChoice: View {
    let item: Contact
    @Binding var choice: Contact?

    var body: some View {
        Button { choice = item } label: {
            HStack {
                DetailRow(item.title, lines: [item.detail])
                Image(systemName: "checkmark")
                    .foregroundStyle(.tint)
                    .opacity(choice == item ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(choice == item ? .isSelected : [])
    }
}
