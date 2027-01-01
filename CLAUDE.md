# CLAUDE.md

A white-label iOS/iPadOS app for hackerspace members: what they need to know, documents, contact
with people, and (later) remote control. Many users have ADHD, ASD or both, so calm, literal,
predictable UI is a hard requirement.

## Commands

```bash
scripts/generate.sh [brand]   # write the .xcodeproj (default brand: pdxhackerspace)
scripts/test.sh               # package tests on the Mac, no simulator
scripts/test-ui.sh [brand]    # build for the simulator and run the UI tests (default: example)
APPEARANCE=dark scripts/test-ui.sh   # the same in Dark Mode
scripts/testflight.sh [brand] # build, sign and send to TestFlight
scripts/lint.sh               # SwiftFormat, SwiftLint, hard-coded-name check
```

The `.xcodeproj` is generated and git-ignored. Change `project.yml` or the xcconfig files, never the project.

## Where things live

| Path | What |
| --- | --- |
| `Config/Brands/<brand>/` | Everything specific to one hackerspace |
| `Packages/SpaceKit` | Logic with no UI: config, networking, auth tokens, services. Tests run on macOS |
| `Packages/SpaceApp` | iOS only: design system, sign-in, feature screens |
| `App/`, `Widgets/` | Thin targets |
| `docs/api-requests/` | What we need backends to add. Update it when you hit a gap |
| `docs/contracts/` | Pinned copies of backend API references |

## Rules

Read the one that covers what you are changing:

- `.claude/rules/ux-accessibility.md`: any UI or wording
- `.claude/rules/white-label.md`: names, URLs, branding, features
- `.claude/rules/architecture.md`: code structure, dependencies, tests
- `.claude/rules/api-integration.md`: anything that talks to a backend
- `.claude/rules/auth-security.md`: sign-in, tokens, storage, logging
- `.claude/rules/notifications.md`: anything that interrupts a member
- `.claude/rules/build-deploy.md`: build settings, CI, releases
