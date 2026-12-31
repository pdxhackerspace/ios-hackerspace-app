import QuickLook
import SpaceCore
import SpaceNetworking
import SpaceServices
import SpaceUI
import SwiftUI

@MainActor
final class DocumentsModule: FeatureModule {
    let id = FeatureID.documents
    let title = "Documents"
    let symbol = "doc.text"
    let links: [SpaceConfig.Link]
    let service: MemberService?
    let documents: Loader<[SharedDocument]>

    init(links: [SpaceConfig.Link], service: MemberService?) {
        self.links = links
        self.service = service
        documents = Loader {
            await service?.cachedDocuments()
        } fetch: {
            try await service?.documents() ?? []
        }
    }

    func screen() -> AnyView { AnyView(DocumentsScreen(module: self)) }
    func homeCards() async throws -> [HomeCard] { [] }
}

/// Copies of documents the member has opened, so they open again without a network.
enum SavedDocuments {
    private static let folder = URL.applicationSupportDirectory.appending(
        path: "documents",
        directoryHint: .isDirectory
    )

    static func url(for document: SharedDocument) -> URL {
        // The name comes from the server, so keep only its last part.
        let name = (document.filename as NSString).lastPathComponent
        return folder.appending(path: "\(document.id)", directoryHint: .isDirectory)
            .appending(path: ["", "/", ".."].contains(name) ? "document" : name)
    }

    static func exists(_ document: SharedDocument) -> Bool {
        FileManager.default.fileExists(atPath: url(for: document).path(percentEncoded: false))
    }

    static func save(_ data: Data, for document: SharedDocument) throws -> URL {
        let url = url(for: document)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }

    static func removeAll() { try? FileManager.default.removeItem(at: folder) }
}

struct DocumentsScreen: View {
    let module: DocumentsModule
    @State private var action = ActionRunner()
    @State private var opened: URL?

    var body: some View {
        LoadedContent(module.documents) { documents in
            List {
                if module.service != nil {
                    TitledSection("For members") {
                        if documents.isEmpty { Text("No documents have been shared yet.") }
                        ForEach(documents) { document in
                            Button { open(document) } label: {
                                DetailRow(document.title, lines: [document.topics?.formatted(.list(type: .and))]) {
                                    if SavedDocuments.exists(document) {
                                        StatusLabel("Saved on this device", symbol: "arrow.down.circle")
                                    }
                                }
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .disabled(action.isWorking)
                        }
                    }
                }
                if !module.links.isEmpty {
                    TitledSection("On the web") { ForEach(module.links) { WebLinkRow($0) } }
                }
            }
            .readableWidth()
        }
        .navigationTitle(module.title)
        .quickLookPreview($opened)
        .problemAlert($action.problem)
    }

    /// Gets the current version, or opens the saved copy when that is not possible.
    private func open(_ document: SharedDocument) {
        guard let service = module.service else { return }
        Task {
            await action.run("Opened \(document.title)") {
                do {
                    opened = try await SavedDocuments.save(service.download(document), for: document)
                } catch APIError.offline where SavedDocuments.exists(document) {
                    opened = SavedDocuments.url(for: document)
                }
            }
        }
    }
}
