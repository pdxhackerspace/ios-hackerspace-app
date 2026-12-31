# White-labelling

- A space's name, hostnames, links and branding appear only under `Config/Brands/<brand>/`.
  `scripts/check-names.sh` fails the build otherwise. Docs may use them as examples.
- Build-time values (bundle ID, display name, URL scheme, icon, accent colour) live in
  `Brand.xcconfig` and `Assets.xcassets`. Everything else lives in `space.json`.
- `example` is a fictional space running on sample data. It must always build and pass UI tests:
  it is the proof that nothing is hard-coded.
- UI text says "the space" or uses `space.name`. Never write a space's name into a string.
- A feature shows only if it is listed in `features`, its service is configured, and that service
  has the capability it needs. Otherwise it is absent: no disabled tabs, no "coming soon".
- `capabilities` describe what the deployed backend really supports. Turn one on only once that
  backend has shipped it. Names are in `SpaceConfig.swift` and `docs/adding-a-service.md`.
- A service's `kind` picks the adapter. Different software means a new adapter, not new screens.
