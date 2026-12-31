# Build and deployment

- `project.yml` is the source of truth; run `scripts/generate.sh` after changing it.
- iOS and iPadOS 18 minimum. Universal, all orientations, iPad multitasking.
- Swift 6 mode. Warnings are errors in CI.
- One brand per build, chosen with `BRAND`. CI builds `pdxhackerspace` and `example`.
- No secrets in the repository. OIDC client IDs are public and may be committed. The signing team
  and local overrides go in `Local.xcconfig` (git-ignored); CI uses its secret store.
- To point at staging: add `space.staging.json` to the brand and set `SPACE_CONFIG = space.staging`
  in `Local.xcconfig`. Settings shows the environment when it is not production.
- Before a pull request: `scripts/lint.sh`, `scripts/test.sh`, `scripts/test-ui.sh` (light and `APPEARANCE=dark`).
- Version is `MARKETING_VERSION` in `Config/Base.xcconfig`; the build number comes from CI.
- `main` is always releasable. Short branches, pull requests, conventional commit subjects.
- TestFlight: `bundle exec fastlane beta`. App Store submission is a deliberate manual step.
- Privacy manifest kept accurate. No analytics or tracking SDKs. Crash reports are Apple's own.
