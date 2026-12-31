import CryptoKit
import Foundation

/// The last good answer to each request, so the app opens to something useful without a network.
/// Holds no tokens. Emptied at sign-in and sign-out.
public actor ResponseCache {
    struct Entry { let body: Data; let savedAt: Date }

    private let folder: URL

    public init(folder: URL) {
        self.folder = folder
    }

    public init(name: String) {
        self.init(folder: URL.cachesDirectory.appending(path: "responses-\(name)", directoryHint: .isDirectory))
    }

    func store(_ body: Data, for url: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #if os(iOS)
            try? body.write(to: file(for: url), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
            try? body.write(to: file(for: url), options: .atomic)
        #endif
    }

    func entry(for url: URL) -> Entry? {
        let file = file(for: url)
        guard let body = try? Data(contentsOf: file),
              let date = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        else { return nil }
        return Entry(body: body, savedAt: date)
    }

    public func removeAll() {
        try? FileManager.default.removeItem(at: folder)
    }

    private func file(for url: URL) -> URL {
        let digest = SHA256.hash(data: Data(url.absoluteString.utf8))
        return folder.appending(path: digest.map { String(format: "%02x", $0) }.joined())
    }
}
