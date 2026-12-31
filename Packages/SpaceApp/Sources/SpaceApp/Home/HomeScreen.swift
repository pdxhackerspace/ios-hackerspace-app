import SpaceCore
import SpaceUI
import SwiftUI

struct HomeContent: Sendable {
    let cards: [HomeCard]
    /// Names of features that could not be checked, so Home never implies all is well when it does not know.
    let unchecked: [String]

    @MainActor
    static func gather(from modules: [any FeatureModule]) async -> HomeContent {
        let checks = modules.map { module in (module.title, Task { try await module.homeCards() }) }
        var cards: [HomeCard] = []
        var unchecked: [String] = []
        for (title, check) in checks {
            do { cards += try await check.value } catch { unchecked.append(title) }
        }
        return HomeContent(cards: HomeCard.ordered(cards), unchecked: unchecked)
    }
}

struct HomeScreen: View {
    @Environment(AppModel.self) private var model
    @State private var isShowingSettings = false
    @State private var wantsSignIn = false

    var body: some View {
        LoadedContent(model.home) { content in
            List {
                TitledSection(model.isSignedIn ? "What to know" : "Coming up") {
                    if content.cards.isEmpty {
                        DetailRow(
                            content.unchecked.isEmpty ? "Nothing needs you right now" : "Not known yet",
                            lines: [content.unchecked.isEmpty ? "New things will be listed here." : nil]
                        )
                    }
                    ForEach(content.cards) { card in CardRow(card: card) }
                    if !content.unchecked.isEmpty {
                        StatusLabel(
                            "Could not check: \(content.unchecked.formatted(.list(type: .and))). Pull down to try again.",
                            symbol: "exclamationmark.circle", tone: .soon
                        )
                    }
                }
                if !model.isSignedIn { GuestSections() }
                let links = model.config.links(in: .web, signedIn: model.isSignedIn)
                if !links.isEmpty {
                    TitledSection("On the web") { ForEach(links) { WebLinkRow($0) } }
                }
            }
            .readableWidth()
        }
        .navigationTitle("Home")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Settings", systemImage: "gearshape") { isShowingSettings = true }
            }
        }
        .sheet(isPresented: $isShowingSettings) {
            guard wantsSignIn else { return }
            wantsSignIn = false
            Task { await model.signIn() }
        } content: {
            SettingsScreen { wantsSignIn = true }
        }
        .id(model.isSignedIn)
    }
}

private struct CardRow: View {
    let card: HomeCard
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        Button {
            if let destination = card.destination { model.open(destination) }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.large) {
                // At the largest sizes the words need the width more than the decoration does.
                if !textSize.isAccessibilitySize {
                    Image(systemName: card.symbol).foregroundStyle(.tint).frame(width: 28).accessibilityHidden(true)
                }
                DetailRow(card.title, lines: [card.detail]) {
                    if card.urgency == .actionNeeded {
                        StatusLabel("Needs you now", symbol: "exclamationmark.triangle.fill", tone: .actionNeeded)
                    }
                }
                if card.destination != nil, !textSize.isAccessibilitySize {
                    Image(systemName: "chevron.forward").font(.footnote).foregroundStyle(.quiet)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

private struct GuestSections: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.config.identity != nil {
            TitledSection("Members") {
                PrimaryButton("Sign in", isWorking: model.isSigningIn) { Task { await model.signIn() } }
                    .listRowSeparator(.hidden)
            }
        }
        TitledSection("About \(model.config.space.name)") {
            Text(model.config.space.about)
            if let text = model.config.space.joinText {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    Text("How to join").font(.headline)
                    Text(text)
                }
                .accessibilityElement(children: .combine)
            }
            if let url = model.config.space.joinURL { WebLinkRow("More about the space", url: url) }
        }
    }
}
