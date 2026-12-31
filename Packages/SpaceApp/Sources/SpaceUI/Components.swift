import SpaceCore
import SpaceNetworking
import SwiftUI

public enum Spacing {
    public static let small: CGFloat = 4
    public static let medium: CGFloat = 8
    public static let large: CGFloat = 16
}

public extension ShapeStyle where Self == Color {
    /// Supporting text. The system's secondary grey is below the 4.5:1 contrast we require.
    static var quiet: Color { .primary.opacity(0.7) }
}

/// A list section with a title and optional footnote that meet our contrast rule.
public struct TitledSection<Content: View>: View {
    private let title: String?
    private let footnote: String?
    private let content: Content

    public init(_ title: String? = nil, footnote: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.footnote = footnote
        self.content = content()
    }

    public var body: some View {
        Section {
            content
        } header: {
            if let title { Text(title).foregroundStyle(.quiet) }
        } footer: {
            if let footnote { Text(footnote).foregroundStyle(.quiet) }
        }
    }
}

/// What a status means. Always shown as an icon and words together, never colour alone.
public enum StatusTone: Sendable {
    case neutral, good, soon, actionNeeded

    var color: Color {
        switch self {
        case .neutral: .quiet
        case .good: .green
        case .soon: .orange
        case .actionNeeded: .red
        }
    }
}

/// An icon and a word. The word stays in the main text colour so it is always readable.
public struct StatusLabel: View {
    private let text: String
    private let symbol: String
    private let tone: StatusTone

    public init(_ text: String, symbol: String, tone: StatusTone = .neutral) {
        self.text = text
        self.symbol = symbol
        self.tone = tone
    }

    public var body: some View {
        Label { Text(text) } icon: {
            Image(systemName: symbol).foregroundStyle(tone.color).accessibilityHidden(true)
        }
    }
}

/// A title with supporting lines under it. The standard row for every list.
public struct DetailRow<Status: View>: View {
    private let title: String
    private let lines: [String]
    private let status: Status

    public init(_ title: String, lines: [String?] = [], @ViewBuilder status: () -> Status = { EmptyView() }) {
        self.title = title
        self.lines = lines.compactMap(\.self).filter { !$0.isEmpty }
        self.status = status()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text(title).font(.headline)
            ForEach(lines, id: \.self) { Text($0).font(.subheadline).foregroundStyle(.quiet) }
            status.font(.subheadline)
        }
        .padding(.vertical, Spacing.small)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// The one prominent action on a screen.
public struct PrimaryButton: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    private let title: String
    private let isWorking: Bool
    private let action: () -> Void

    public init(_ title: String, isWorking: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.isWorking = isWorking
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            // The title keeps its place so the button does not change size while working.
            Text(title).font(.headline).foregroundStyle(titleStyle).frame(maxWidth: .infinity, minHeight: 32)
        }
        .buttonStyle(.borderedProminent)
        .disabled(isWorking)
        .accessibilityValue(isWorking ? "Working" : "")
    }

    /// The accent colour is light in Dark Mode, so the system's white title would be unreadable on it.
    private var titleStyle: AnyShapeStyle {
        guard isEnabled, !isWorking else { return AnyShapeStyle(.secondary) }
        return AnyShapeStyle(colorScheme == .dark ? Color.black : Color.white)
    }
}

/// A text field whose question stays visible after typing, so nobody has to remember it.
public struct LabeledField: View {
    private let label: String
    private let lines: Int
    @Binding private var text: String

    public init(_ label: String, text: Binding<String>, lines: Int = 1) {
        self.label = label
        self.lines = lines
        _text = text
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text(label).font(.subheadline).foregroundStyle(.quiet).accessibilityHidden(true)
            TextField("", text: $text, axis: .vertical)
                .lineLimit(lines...)
                .frame(minHeight: 32)
                .accessibilityLabel(label)
        }
    }
}

/// Shows a loader's content, with one consistent way to say loading, failed and out of date.
public struct LoadedContent<Value: Sendable, Content: View>: View {
    private let loader: Loader<Value>
    private let content: (Value) -> Content

    public init(_ loader: Loader<Value>, @ViewBuilder content: @escaping (Value) -> Content) {
        self.loader = loader
        self.content = content
    }

    public var body: some View {
        Group {
            if let value = loader.value {
                content(value)
                    .safeAreaInset(edge: .bottom) {
                        if let error = loader.error { StaleNotice(error: error, savedAt: loader.savedAt) }
                    }
            } else if let error = loader.error {
                ProblemView(error) { Task { await loader.load() } }
            } else {
                VStack(spacing: Spacing.medium) {
                    ProgressView()
                    Text("Loading").foregroundStyle(.quiet)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
        .task { await loader.load() }
        .refreshable { await loader.load() }
    }
}

/// Says that the content on screen is an older copy, and why.
struct StaleNotice: View {
    let error: APIError
    let savedAt: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            StatusLabel(error.title, symbol: "exclamationmark.circle", tone: .soon).font(.subheadline.bold())
            if let savedAt {
                Text("Showing what was saved: \(DateText().moment(savedAt, now: Date())). Pull down to try again.")
                    .font(.subheadline)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background)
        .accessibilityElement(children: .combine)
    }
}

public struct ProblemView: View {
    private let error: APIError
    private let retry: (() -> Void)?

    public init(_ error: APIError, retry: (() -> Void)? = nil) {
        self.error = error
        self.retry = retry
    }

    public var body: some View {
        ContentUnavailableView {
            Label(error.title, systemImage: error == .offline ? "wifi.slash" : "exclamationmark.circle")
        } description: {
            Text(error.advice)
        } actions: {
            if let retry { Button("Try again", action: retry).buttonStyle(.bordered) }
        }
    }
}

public extension View {
    /// Keeps lines a comfortable length on iPad.
    func readableWidth() -> some View { modifier(ReadableWidth()) }

    /// Shows what went wrong with an action, without losing anything on screen.
    func problemAlert(_ error: Binding<APIError?>) -> some View {
        alert(
            error.wrappedValue?.title ?? "",
            isPresented: Binding { error.wrappedValue != nil } set: { if !$0 { error.wrappedValue = nil } },
            presenting: error.wrappedValue
        ) { _ in
            Button("Close", role: .cancel) {}
        } message: { Text($0.advice) }
    }
}

private struct ReadableWidth: ViewModifier {
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .contentMargins(.horizontal, max(Spacing.large, (width - 720) / 2), for: .scrollContent)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}
