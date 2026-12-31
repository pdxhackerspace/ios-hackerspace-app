# prusa-print-history

Reference used: `docs/contracts/prusa-print-history.md`.

## 1. Accept Authentik access tokens

See [the shared change](README.md#shared-change-accept-authentik-access-tokens). This is the only thing
standing between the app and all of its printer features.

- Token kind: treat it like a `personal` token with the `read_write_delete` access level, still limited by
  the admin's cap for member tokens. The app needs `DELETE` for "This is not my print".
- `users.uid` holds the `sub`. The kiosk's `member_id` claim is a different value; do not mix them up.
- The setting that can refuse API tokens from outside the shop network must not apply to app tokens,
  or must have its own switch. Members use the app at home.

Already used by the app, no change needed: `GET /printers`, `GET /jobs?mine=true`, `PUT` and `DELETE
/jobs/:id/claim`, `GET /clear_options`, `POST /jobs/:id/clearance`, `POST /printers/:id/problems`.

## 2. Tell the hub when a print changes

For push notifications. When a claimed print finishes, stops or needs attention, call member-zone
([Push, step 2](member-zone.md#7-push-notifications)) from `JobNotificationService`, where email and Slack
messages are already sent. Until then the app checks in the background, which can be up to hours late.

## 3. Useful later

- A photo of the print: `photo_path` on the job, fetched with the same token, hidden for private prints
  as on the web.
- Document the possible values of a printer's `status`. The app treats `offline`, `unknown` and a missing
  value as offline, and any other value on an idle printer as available.
- `ETag` on `GET /printers` and `GET /jobs`, so checking for changes costs little.
