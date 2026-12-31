import SafariServices
import SpaceCore
import SwiftUI

/// A web page shown over the app, so the member does not lose their place.
struct SafariPage: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context _: Context) -> SFSafariViewController { SFSafariViewController(url: url) }
    func updateUIViewController(_: SFSafariViewController, context _: Context) {}
}

public struct WebLinkRow: View {
    private let title: String
    private let detail: String?
    private let url: URL
    private let external: Bool
    @State private var isShowing = false
    @Environment(\.openURL) private var openURL

    public init(_ link: SpaceConfig.Link) {
        self.init(link.title, detail: link.detail, url: link.url, external: link.external ?? false)
    }

    public init(_ title: String, detail: String? = nil, url: URL, external: Bool = false) {
        self.title = title
        self.detail = detail
        self.url = url
        self.external = external
    }

    public var body: some View {
        Button {
            if external { openURL(url) } else { isShowing = true }
        } label: {
            HStack {
                DetailRow(title, lines: [detail])
                Image(systemName: external ? "arrow.up.forward.app" : "safari")
                    .foregroundStyle(.quiet)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint(external ? "Opens another app" : "Opens a web page")
        .fullScreenCover(isPresented: $isShowing) { SafariPage(url: url).ignoresSafeArea() }
    }
}
