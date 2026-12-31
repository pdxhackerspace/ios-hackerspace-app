# Talking to backend APIs

## In the app
- All HTTP goes through `APIClient`. No `URLSession` in features.
- HTTPS only. Hosts come from `space.json`.
- Build from the backend's published reference and pin a copy in `docs/contracts/`.
- If the API lacks something, write it up in `docs/api-requests/<backend>.md` and put the feature
  behind a capability. Never scrape HTML or call the web UI's own routes.
- Decode leniently: ignore unknown fields, map unknown enum values to `.unknown`, make anything the
  contract calls nullable optional. One bad row must not lose the list (`LossyArray`).
- Act on HTTP status and error `code`, never on `message`.
- `401`: refresh once and retry once, then ask for sign-in. `403`: say so, do not retry.
  `409`: someone changed it first; re-read, then show the new state. `429`: honour `Retry-After`.
  Network or `5xx`: keep the cached content, offer a retry.
- Never poll faster than once a minute, and not in the background except through the system's
  background refresh.
- Never retry a write automatically. Disable the button while one is in flight.
- Show only actions the server allows (`actions` in the response). Never infer permission.
- No personal data or tokens in URLs or logs.

## Contract every backend should share
- `/api/v1`, additive changes only within a version.
- `Authorization: Bearer`, accepting access tokens issued by the space's identity provider.
- Errors: `{ "error": { "code", "message", "details" } }`.
- ISO 8601 times, integer IDs, `page`/`per_page` with totals in `meta`.
- `GET /api/v1/me`, and a machine-readable reference served by the app.
- Each resource carries `actions`: what this caller may do to it now.
- Never say why a token was refused; log it instead.
