# Hackerspace member app: plan

An iOS/iPadOS app for hackerspace members. Its job is communication: tell members what they need to know, get them to the documents they need, help them reach each other, and let them control things at the space remotely.

Built first for PDX Hackerspace, but white-labelled so another space can ship it by supplying names, URLs and branding.

Status: main decisions made on 2026-12-31 (see [Decisions](#decisions)). Items still marked **(default)** are my assumption until you say otherwise; they are under [Still open](#still-open).

---

## 1. What exists today

All three backends are Rails apps that sign users in to the web UI through Authentik (OIDC). Their JSON APIs do **not** accept Authentik tokens; each has its own bearer-token scheme.

| Backend | API today | API auth today | Gap for a mobile app |
| --- | --- | --- | --- |
| member-zone | `/api/v1`: `me`, `members`, parking notices and photos, OpenAPI at `/api/v1/openapi.json` | Per-user API tokens with scopes; error envelope `{error:{code,message,details}}`; page/per_page pagination | No membership status, billing, documents, messages, trainings or notification endpoints |
| event-manager | `/api/v1/occurrences` (read-only query), plus `/events.json` | Two shared env-var tokens (public / members), not per-user | No per-user identity, RSVP, favorites or reminders over the API |
| prusa-print-history | `/api/v1`: `me`, printers, jobs, claims, clearances, problems; docs at `/api/v1/docs` | Per-user `pph_` tokens with access levels; same style of error envelope | Closest to ready; needs a way for the app to get a token without the user pasting one |

Two things follow:

1. **Sign-in to Authentik can be built now**, without touching the backends.
2. **Turning that sign-in into API access is the main backend work**, and it is the same piece of work in all three apps. See [section 5](#5-authentication).

Local toolchain: Xcode 27.3, Swift 6.4. Not installed: XcodeGen, SwiftLint, SwiftFormat, fastlane.

---

## 2. Principles

1. **Calm by default.** The members who use this often have ADHD, ASD or both. Every screen has one job, says it plainly, and does not move, flash or nag. This is a rule, not a preference ([section 4](#4-ux-rules-neurodivergent-first)).
2. **Nothing space-specific in code.** Names, URLs, colours, wording and which features exist all come from configuration.
3. **Each backend is a plug-in.** The app core knows about "services" and "features", not about Member Zone. A space without 3D printers leaves that module out.
4. **Boring technology.** SwiftUI, Swift concurrency, URLSession, Keychain. One third-party dependency (AppAuth) for the security-critical OIDC flow.
5. **The server decides.** The app never infers permissions; it shows what the API says the member can do (print-history's `actions` object is the model).

---

## 3. Architecture

### 3.1 Layout

A thin app target over local Swift packages, so most code builds and tests without the simulator.

```text
ios-hackerspace-app/
  CLAUDE.md                     # short; points at .claude/rules/
  .claude/rules/                # the rule files (section 8)
  project.yml                   # XcodeGen: the .xcodeproj is generated, not committed
  Config/
    Base.xcconfig               # shared build settings
    Brands/
      pdxhackerspace/
        Brand.xcconfig          # bundle id, display name, URL scheme, team id
        space.json              # runtime config: URLs, OIDC, enabled features, links
        Assets.xcassets         # icon, logo, accent colour
        Strings.xcstrings       # wording overrides (optional)
      example/                  # a fictional space: proves nothing is hard-coded
  App/                          # @main, composition root, tab shell
  Packages/
    SpaceCore/                  # config model, feature registry, logging
    SpaceAuth/                  # OIDC sign-in, token store, per-service credentials
    SpaceNetworking/            # HTTP client, error model, pagination, caching
    SpaceUI/                    # design tokens and the small set of shared components
    Features/
      Home/                     # "what do I need to know right now"
      Membership/               # member-zone
      Events/                   # event-manager
      Printers/                 # prusa-print-history
      Documents/
      Controls/
      Settings/
  Tests/                        # per-package unit tests; one UI smoke test
  docs/
    setup-authentik.md
    adding-a-brand.md
    adding-a-service.md
```

### 3.2 White-labelling

Two layers:

- **Build-time (`Brand.xcconfig`, assets):** things Apple fixes at build: bundle identifier, display name, icon, URL scheme, signing team. One scheme per brand; `BRAND=pdxhackerspace` selects it.
- **Runtime (`space.json`):** everything else. Bundled in the app, and shaped so it could later be fetched from a well-known URL without a code change.

```json
{
  "space": { "name": "PDX Hackerspace", "shortName": "PDX Hackerspace", "supportURL": "https://…" },
  "identity": {
    "issuer": "https://auth.example.org/application/o/member-app/",
    "clientID": "…",
    "redirectURI": "org.example.memberapp:/oauth/callback",
    "scopes": ["openid", "profile", "email", "offline_access"]
  },
  "services": {
    "membership": { "kind": "member-zone", "baseURL": "https://members.example.org" },
    "events":     { "kind": "event-manager", "baseURL": "https://events.example.org" },
    "printers":   { "kind": "prusa-print-history", "baseURL": "https://printers.example.org" }
  },
  "features": ["home", "membership", "events", "printers", "documents", "controls"],
  "links": [ { "title": "Wiki", "url": "https://…" } ]
}
```

Rules that keep it honest:

- The strings "PDX", "pdxhackerspace" and any real hostname may appear only under `Config/Brands/`. CI greps for them elsewhere and fails.
- The `example` brand must always build. It is the test that white-labelling still works.
- A feature that is not listed, or whose service is missing, does not appear. No disabled tabs, no "coming soon".
- `kind` selects an adapter. A space running different software writes a new adapter against the same feature protocol; the feature UI does not change.

### 3.3 Feature modules

Each feature exposes the same three things to the shell: an optional tab, zero or more **Home cards** (the "what you need to know" summary), and its notification categories. Home is just the cards from every enabled feature, ordered by urgency. That is how "3D printer finished", "dues are late" and "your class is tomorrow" end up on one screen without Home knowing about any of them.

### 3.4 State and data

- SwiftUI with `@Observable` models; Swift 6 strict concurrency on.
- Each feature has a repository that returns cached data immediately and refreshes behind it. The app must open to useful content with no network.
- Cache is a small on-disk store per service, wiped on sign-out. Nothing sensitive outside the Keychain.

---

## 4. UX rules (neurodivergent-first)

These go into `.claude/rules/ux-accessibility.md` and are checked in review. In short:

**Focus**
- One primary purpose and at most one primary action per screen.
- Most important thing first, at the top, in plain words. Status before detail.
- No more than five tabs. No hamburger menus, no nested tab bars, no carousels.
- Progressive disclosure: summary first, detail on tap. Never a wall of settings.

**Predictability**
- The same thing looks and behaves the same everywhere. One component per job, from `SpaceUI`.
- Standard iOS navigation and controls. No custom gestures as the only way to do something.
- Nothing moves on its own: no auto-advancing content, no layout shift after load (reserve the space), no auto-playing anything.
- Every action confirms what happened, in place. Destructive or remote-control actions ask first and can be undone where the backend allows.

**Low sensory load**
- No decorative animation. Honour Reduce Motion, Reduce Transparency, Increase Contrast, and Dark Mode.
- Colour is never the only signal: pair it with an icon and a word.
- A restrained palette: one accent colour from the brand, semantic colours for status only.
- No badges, red dots or counters except for things that need the member to act.
- No sounds or haptics except for an explicit user action or a notification they opted into.

**Readable**
- System font, Dynamic Type everywhere up to the accessibility sizes, nothing truncated at large sizes.
- Left-aligned text, short lines, generous spacing, 44pt minimum touch targets.
- Literal language. No idioms, jokes, sarcasm or vague labels ("Oops!", "Something went wrong"). Say what happened and what to do next.
- Exact times and dates alongside relative ones ("Tomorrow, Thu 7 Jan, 6:30 PM"), exact amounts, exact names.
- Buttons are verbs that say what they do ("Claim this print"), never "OK" / "Submit".

**Respect attention and anxiety**
- Notifications are opt-in per category, with a plain description of what each will send and how often. A single switch turns everything off.
- No streaks, nudges, dark patterns, or artificial urgency. Deadlines are stated once, clearly, with the date.
- Billing and membership problems are stated neutrally with the next step. No blame, no alarm colours unless action is required today.
- No time limits on any screen. Sessions do not expire mid-task; forms keep what was typed.
- Loading shows a quiet placeholder; errors always include a retry and never lose the screen's existing content.
- Empty states say what would be here and why it is not.

**Accessibility floor**
- WCAG 2.2 AA contrast, VoiceOver labels on everything, logical focus order, full support for Voice Control and Switch Control, works in both orientations and in iPad split view.

Every pull request that changes UI answers a short checklist drawn from the above.

---

## 5. Authentication

### 5.1 Sign-in with Authentik (buildable now)

OIDC Authorization Code flow with PKCE, as a public client, in the system browser sheet.

**Authentik side** (written up in `docs/setup-authentik.md`):

1. Create an **OAuth2/OpenID Provider**: client type *Public*; redirect URI set to the brand's custom scheme, strict match (`org.example.memberapp:/oauth/callback`); scopes `openid`, `profile`, `email`, `offline_access`; a sensible access-token lifetime (minutes) and refresh-token lifetime (weeks).
2. Create an **Application** bound to that provider; note its slug. The issuer is `https://<authentik>/application/o/<slug>/`.
3. Bind the application to the members group so only members can sign in.
4. Put issuer, client ID and redirect URI in the brand's `space.json`; put the URL scheme in `Brand.xcconfig`.

**App side** (`SpaceAuth`):

- AppAuth-iOS over `ASWebAuthenticationSession`. Endpoints come from discovery (`.well-known/openid-configuration`); nothing but the issuer is configured.
- PKCE (S256), `state` and `nonce` checked. No client secret anywhere in the app.
- Tokens in the Keychain, `AfterFirstUnlockThisDeviceOnly`, not synced to iCloud.
- Refresh is serialised through one actor so concurrent requests cannot race a refresh-token rotation.
- Sign-out revokes the refresh token, calls the end-session endpoint, and wipes Keychain and cache.
- If refresh fails, the member sees one calm "Please sign in again" screen, not a stack of errors.

### 5.2 From sign-in to API access (needs backend work; design only for now)

The app hides this behind one protocol, so the choice does not block app work:

```swift
protocol ServiceCredentialProvider {
    func authorize(_ request: inout URLRequest, for service: ServiceID) async throws
}
```

**Decided: backends accept Authentik access tokens.** Each API validates the JWT against Authentik's JWKS, checks issuer and audience, and maps the subject to its user. One token in the app, standard OAuth resource-server behaviour, and about the same small change in each Rails app. Existing per-app API tokens stay for scripts and kiosks.

Public (signed-out) requests carry no token and get only what each backend already treats as public.

Until that lands in a backend, features run against recorded fixtures, and print-history can be exercised with a pasted personal token in debug builds only.

---

## 6. Rules for talking to backend APIs

Goes into `.claude/rules/api-integration.md`.

**For the app**
- All HTTP goes through `SpaceNetworking`. No `URLSession` calls in features.
- HTTPS only. Base URLs come from `space.json`; no host is ever written in code.
- The contract is the backend's published spec (member-zone's OpenAPI, print-history's `docs/api.md`). Models are written from the spec, and a copy of the spec is pinned in the repo so a diff shows when it moved.
- Decode leniently: ignore unknown fields, treat unknown enum values as `.unknown`, never crash on a missing optional. Backends promise additive change within `v1`; the app must survive it.
- Program against the error `code` and HTTP status, never the `message`. One shared error type maps the common envelope to user-facing wording.
- `401` → one silent refresh and retry, then sign-in. `403` → say the member lacks access; do not retry. `429` → honour `Retry-After`. `5xx`/network → show cached data, offer retry, back off.
- Respect rate limits (120/min per token is typical): no polling faster than once a minute, pause when backgrounded, use `ETag`/`If-None-Match` where offered.
- Writes are never retried automatically unless the endpoint is idempotent. Remote-control actions are sent once and the result shown.
- Never log tokens, emails, or response bodies. Never put personal data in a URL.
- Ask for the least: the smallest scope and the smallest page that does the job.
- Show only actions the server says are allowed.

**For the backends, as we extend them** (a shared contract so every service feels the same to the app)
- Versioned under `/api/v1`; additive changes only within a version.
- One error envelope: `{ "error": { "code", "message", "details" } }`.
- ISO 8601 UTC timestamps, integer IDs, `page`/`per_page` with totals, `GET /api/v1/me`.
- A machine-readable spec served by the app itself.
- Each resource carries an `actions` object describing what the caller may do.
- Any API change this app needs is proposed as an issue or PR on that backend's repo, with the spec updated in the same change. The app never depends on unmerged behaviour, and never scrapes HTML.

---

## 7. Build and deployment rules

Goes into `.claude/rules/build-deploy.md`.

- **Project generation:** `project.yml` (XcodeGen) is the source of truth; the `.xcodeproj` is generated and git-ignored. Build settings live in xcconfig files, not in the project.
- **Targets:** iOS and iPadOS 18+, universal, portrait and landscape, iPad multitasking supported.
- **Language:** Swift 6 mode, strict concurrency, warnings as errors in CI.
- **Dependencies:** Swift Package Manager only, versions pinned, `Package.resolved` committed. A new dependency needs a written reason.
- **Style:** SwiftFormat and SwiftLint with committed configs, run in CI.
- **Secrets:** none in the repo, ever. OIDC client IDs are public and may be committed; signing material and App Store Connect keys live in CI secrets. `Local.xcconfig` (git-ignored) holds per-developer overrides such as the team ID.
- **Environments:** each brand can define `dev`, `staging` and `production` service URLs; debug builds default to non-production and show which one in Settings.
- **Tests:** unit tests for every package (`swift test` where possible); decoding tests against recorded fixtures for every endpoint used; one UI smoke test per brand (launch, sign-in screen visible); an automated accessibility audit on main screens.
- **CI (GitHub Actions, macOS runner):** on every PR, generate the project, lint, build and test the `pdxhackerspace` and `example` brands, and run the hard-coded-name check.
- **Release:** semantic version in one xcconfig; build number from CI. `main` is always releasable. Tagged builds go to TestFlight via fastlane with an App Store Connect API key; App Store submission is a manual, deliberate step.
- **Privacy:** a privacy manifest (`PrivacyInfo.xcprivacy`), no third-party analytics or tracking SDKs, crash reporting limited to Apple's own.
- **Git:** short-lived branches, PRs into `main`, conventional commit subjects.
- **Another space shipping it:** copy `Config/Brands/example`, fill it in, build with their own Apple developer team. Documented in `docs/adding-a-brand.md`.

---

## 8. Rule files to generate

Kept short so they are actually read. `CLAUDE.md` is an index plus the commands; the detail lives in `.claude/rules/`.

| File | Covers |
| --- | --- |
| `CLAUDE.md` | What the app is, how to build/test/lint, where things live, pointers to the rules |
| `.claude/rules/ux-accessibility.md` | Section 4 in full, plus the PR checklist |
| `.claude/rules/white-label.md` | Section 3.2: what may be hard-coded where, how brands and features are added |
| `.claude/rules/architecture.md` | Package boundaries, state, concurrency, dependency policy, testing expectations |
| `.claude/rules/api-integration.md` | Section 6 |
| `.claude/rules/auth-security.md` | Section 5, Keychain use, logging, data-at-rest, sign-out |
| `.claude/rules/build-deploy.md` | Section 7 |
| `.claude/rules/notifications.md` | Opt-in categories, wording, frequency limits, quiet defaults |
| `docs/setup-authentik.md` | Step-by-step provider and application setup |
| `docs/adding-a-brand.md`, `docs/adding-a-service.md` | For other hackerspaces |

---

## 9. Phases

**Phase 0: foundations** (no backend changes needed)
1. `git init`, `.gitignore`, licence (MIT, matching the backends **(default)**).
2. Write the rule files and docs in section 8.
3. Install XcodeGen, SwiftLint, SwiftFormat; write `project.yml`, xcconfigs, and the `pdxhackerspace` and `example` brands.
4. Create the packages with empty public surfaces; app builds and launches to a branded shell.
5. CI workflow: generate, lint, build both brands, test.

**Phase 1: basic app with Authentik sign-in** (the first thing you can hold)
1. I draft an Authentik blueprint (`docs/authentik-blueprint.yaml`) for the provider and application; you apply it to the staging Authentik and give me the issuer URL and client ID.
2. `SpaceCore`: load and validate `space.json`; feature registry.
3. `SpaceAuth`: discovery, PKCE sign-in, Keychain store, refresh actor, sign-out.
4. `SpaceUI`: tokens (spacing, type, colour), and the first components: status card, primary button, empty/error/loading states.
5. Screens: Home, usable signed out (public placeholder cards, "how to join", a clear "Sign in" action) and signed in (the member's name from the ID token, member placeholder cards); Settings (account, sign in/out, environment, licences).
6. Tests: config decoding, token refresh logic with a fake server, UI smoke test.
7. Run it in the simulator, sign in against real Authentik, check every screen with VoiceOver, largest Dynamic Type, Dark Mode and Reduce Motion.

*Done when:* a guest can open the app and see the public shell without signing in; a member can sign in through Authentik, see their name, relaunch and still be signed in, and sign out; and the `example` brand builds with no PDX strings in it.

**Phase 2: read-only information** (starts the backend work)
- Implement Authentik-token acceptance (5.2) in the backends.
- Guests: public events and how to join, with no sign-in.
- Printers first (API is nearly complete): printer status, my prints, Home card.
- Events: upcoming, mine, detail. Needs per-user access on event-manager.
- Membership: status, billing state, trainings. Needs new member-zone endpoints.
- Documents: Member Zone documents (list and open in Quick Look, offline copies of pinned ones) and wiki pages (curated links from `space.json`, opened in an in-app browser sheet).

**Phase 3: notifications**
- Member Zone is the hub: it registers devices, holds the APNs key, and sends every push; the other backends ask it to send. Its existing notification preferences and opt-outs apply.
- Categories: membership and billing, my prints, events I care about, space announcements. All off until chosen.
- Until then: background refresh plus local notifications for things the app can compute itself (an event starting soon).

**Phase 4: actions and communication**
- Claim / clear prints, report a printer problem, RSVP, parking notices.
- Space announcements (one-way, from Member Zone).
- Contact a person about a specific thing (a trainer, an event host, the board) through Member Zone messages.
- Links into Slack: open the right channel or person. No chat inside the app.
- Controls: stays an empty pluggable module until we know what to control. When it is used, each action sits behind an explicit confirmation and a server-granted permission.

**Phase 5: polish and release**
- Widgets and Live Activities for a running print; iPad layouts; App Store listing; TestFlight to members; a real second brand as a trial.

---

## Decisions

Made 2026-12-31.

| Topic | Decision |
| --- | --- |
| Distribution | One app per hackerspace, each published under that space's own Apple developer account |
| API access | Backends accept Authentik-issued access tokens directly |
| Push notifications | Member Zone is the hub and holds the APNs key |
| Authentik setup | Importable blueprint, applied to a staging instance first |
| Remote control | Undecided; Controls ships as an empty pluggable module |
| Communication | Space announcements, contact-a-person via Member Zone messages, links into Slack. No in-app member-to-member chat |
| Documents | Member Zone documents and a wiki |
| Audience | Guests too: public events and how to join without signing in; member features after sign-in |
| Minimum OS | iOS/iPadOS 18 |

## Still open

None of these block Phase 0. Defaults in brackets.

1. **Apple developer account.** A PDX Hackerspace organisation account, or yours to start? Bundle identifier prefix? [`org.pdxhackerspace.memberapp`]
2. **Repository.** Under `pdxhackerspace` on GitHub, public, MIT? [yes]
3. **Staging URLs.** The staging Authentik host, and whether the three backends have staging instances too. Needed for Phase 1.
4. **Wiki.** Its URL and whether it needs sign-in, to decide between plain links and something richer.
5. **Android.** Any expectation of it later? It would not change this plan.
6. **Remote control.** What to control, and what it sits behind, when you know.
