# Hackerspace member app

An iPhone and iPad app for members and guests of a hackerspace. Built for PDX Hackerspace, and made so that
any space can ship its own version by filling in one folder.

- **Guests** see public events, documents, and how to join.
- **Members** sign in with the space's own identity provider (such as Authentik) and see what needs them:
  membership, their 3D prints, parking permits, messages and announcements.
- **Calm by design.** Many of us have ADHD, ASD or both. One purpose per screen, literal wording, nothing
  that moves by itself, and no notification you did not ask for. The rules are in
  [.claude/rules/ux-accessibility.md](.claude/rules/ux-accessibility.md).

## Try it

You need a Mac with Xcode 27 and Homebrew.

```bash
brew install xcodegen swiftlint swiftformat
scripts/generate.sh example   # a made-up space with sample data: every feature works, no server needed
open MemberApp.xcodeproj
```

Run `scripts/generate.sh` without a name for the PDX Hackerspace version.

## Documentation

| | |
| --- | --- |
| [Make it yours](docs/adding-a-brand.md) | For another hackerspace |
| [Set up sign-in](docs/setup-authentik.md) | Authentik, with an importable blueprint |
| [Services and capabilities](docs/adding-a-service.md) | How features switch on |
| [What backends need to add](docs/api-requests/README.md) | API requests for each service |
| [Releasing](docs/releasing.md) | TestFlight and the App Store |
| [The plan](PLAN.md) | Decisions, and what is done |

MIT licensed.
