# Make the app for your own hackerspace

You need a Mac with Xcode, an Apple developer account, and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

1. Copy `Config/Brands/example` to `Config/Brands/<your-space>`. Use lower-case letters.
2. In `Brand.xcconfig`, set:
   - `BRAND_BUNDLE_ID`: a reverse domain name you control, such as `org.yourspace.memberapp`
   - `BRAND_DISPLAY_NAME`: the name under the icon
   - `BRAND_URL_SCHEME`: the same as the bundle ID
3. In `Assets.xcassets`, replace `AppIcon` (one 1024 by 1024 PNG without transparency) and
   `AccentColor` (light and dark). Write colour components with decimals, such as `"1.000"`. The accent
   colour needs a contrast of at least 4.5:1 against white, and its dark version against black.
4. In `space.json`:
   - Remove `sampleData`, and set `environment` to `production`.
   - Fill in `space`, `identity` and `links`. Delete `identity` if you have no member sign-in.
   - List only the services you run, and only the capabilities they have. See
     [adding-a-service.md](adding-a-service.md).
   - Put `features` in the order you want the tabs.
5. Set up sign-in: [setup-authentik.md](setup-authentik.md). Any OpenID Connect provider with PKCE works.
6. Copy `Local.xcconfig.example` to `Local.xcconfig` and add your team ID.
7. Run `scripts/generate.sh <your-space>`, open `MemberApp.xcodeproj`, and run it.
8. Run `scripts/test.sh`. It checks every brand's `space.json` and colours.

## `space.json` links

| Field | Meaning |
| --- | --- |
| `place` | `documents` or `web` (the list at the end of Home) |
| `membersOnly` | Show only when signed in |
| `replacedBy` | Leave the link out once this feature works in the app |
| `external` | Open outside the app. Use it for Slack: `https://<workspace>.slack.com/archives/<channel id>` |
