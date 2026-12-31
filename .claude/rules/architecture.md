# Architecture

- Dependencies point one way: app targets → `SpaceApp` → `SpaceKit`. Inside `SpaceKit`:
  `SpaceServices` → `SpaceAuth`, `SpaceNetworking` → `SpaceCore`.
- `SpaceKit` never imports UIKit or SwiftUI, so its tests run on a Mac in seconds. Put logic there.
- `SpaceApp` holds screens. Views read models; they do not build requests or parse data.
- Swift 6 language mode, strict concurrency. Shared mutable state lives in an actor or on the main
  actor. No `@unchecked Sendable` or `nonisolated(unsafe)` without a comment that says why it is safe.
- `@Observable` models. Screens load through `Loader`: cached value first, then a refresh.
- Each feature is a `FeatureModule`: a tab and its Home cards. Home knows about no feature by name.
- Dependencies: Swift Package Manager, exact versions, `Package.resolved` committed. A new one needs
  a written reason in the pull request. AppAuth is the only one today.
- Tests: every endpoint has a fixture and a decoding test; every rule about dates, money, errors or
  permissions has a unit test. Test behaviour, not implementation.
- Dates and time zones: inject `now`, `Calendar` and `Locale`. Never call `Date()` inside logic.
- An Android app is planned. Keep rules that both apps need in `space.json`, the API contracts and
  `docs/`, not buried in Swift.
