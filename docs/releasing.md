# Releasing

## Once, for each brand
1. In your Apple developer account, register the bundle ID and the same ID with `.widgets` added.
2. In App Store Connect, create the app record with that bundle ID.
3. Create an App Store Connect API key with the App Manager role. Keep the `.p8` file outside the repository.
4. Replace the placeholder icon in the brand's `Assets.xcassets`.

## Each TestFlight build
1. Update `MARKETING_VERSION` in `Config/Base.xcconfig` if this is a new version.
2. Run `scripts/lint.sh`, `scripts/test.sh` and `scripts/test-ui.sh` (light and `APPEARANCE=dark`).
3. Look at the app at the largest text size, in Dark Mode and with VoiceOver.
4. Upload:

```bash
export DEVELOPMENT_TEAM=… ASC_KEY_ID=… ASC_ISSUER_ID=… ASC_KEY_PATH=~/keys/AuthKey.p8
bundle install
BRAND=pdxhackerspace bundle exec fastlane beta
```

5. In App Store Connect, add the build to a testing group.

## App Store
A deliberate manual step in App Store Connect.
- Text to start from is in `docs/store/listing.md`.
- Privacy answers: the app collects no data for the developer. Members' data goes only to the space's
  own servers, for the features they use. Check this against Apple's current definitions.
- Reviewers need to get in. Give them a test member account on your identity provider, or attach
  screenshots from the `example` brand and explain that membership is needed.
