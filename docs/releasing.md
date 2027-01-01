# Releasing

## Once, for each brand
1. Sign in to your paid Apple developer account in Xcode (**Settings → Accounts**), and put its team ID in
   `Local.xcconfig`.
2. Run `CHECK_ONLY=1 scripts/testflight.sh <brand>`. It builds and signs the app without sending it, and
   registers the bundle IDs for the app and its widgets.
3. In App Store Connect, create the app: **Apps → + → New App**, platform iOS, and choose that bundle ID.
   Apple has no way to do this step from a script.
4. Replace the placeholder icon in the brand's `Assets.xcassets`.

## Each TestFlight build
1. Update `MARKETING_VERSION` in `Config/Base.xcconfig` if this is a new version.
2. Run `scripts/lint.sh`, `scripts/test.sh` and `scripts/test-ui.sh` (light and `APPEARANCE=dark`).
3. Look at the app at the largest text size, in Dark Mode and with VoiceOver.
4. Commit everything, then upload:

```bash
scripts/testflight.sh pdxhackerspace
```

   To use an App Store Connect key instead of the account in Xcode, set `ASC_KEY_PATH`, `ASC_KEY_ID` and
   `ASC_ISSUER_ID`. Keep the key file outside the repository.

5. In App Store Connect, add the build to a testing group.

## App Store
A deliberate manual step in App Store Connect.
- Text to start from is in `docs/store/listing.md`.
- Privacy answers: the app collects no data for the developer. Members' data goes only to the space's
  own servers, for the features they use. Check this against Apple's current definitions.
- Reviewers need to get in. Give them a test member account on your identity provider, or attach
  screenshots from the `example` brand and explain that membership is needed.
