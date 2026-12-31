# event-manager

Reference used: `docs/contracts/event-manager.md`, and `GET /events.json` as it answered on 2026-12-31.

Public events work in the app today through `/events.json`. Please keep these fields of `occurrences`:
`id`, `slug`, `occurs_at`, `duration`, `is_cancelled`, `is_postponed`, `in_progress`, `open_to`,
`description`, `location.name`, and `event.title`, `event.description`, `event.hosts`,
`event.location.name`. The app leaves out rows whose `open_to` is `null`, which are masked private events.

## 1. Accept Authentik access tokens on `/api/v1`

See [the shared change](README.md#shared-change-accept-authentik-access-tokens). Today the endpoint takes
two shared tokens and does not know who is asking.

With a member's token:

- Use the `members` audience, and show in full the private events this member may see on the web.
- Turn the endpoint on when `MOBILE_OIDC_ISSUER` is set, even if both `QUERY_API_TOKEN_*` are unset.
- `users.provider` is `authentik` and `users.uid` is the `sub`.

## 2. More rows

The app asks for `GET /api/v1/occurrences?limit=100`. The maximum is 20 and a larger value is a `400`.
Please allow 100 for member tokens. Two or three weeks of events is more than 20 rows.

## 3. The member's own RSVP (*proposed*)

Add three fields to each row's `rsvp`:

```json
"rsvp": {
  "enabled": true, "requirement": "required", "capacity": 6, "spots_left": 2,
  "mine": "going",
  "can_rsvp": false,
  "can_cancel": true
}
```

| Field | Meaning |
| --- | --- |
| `mine` | `going`, `waitlisted`, or `null` |
| `can_rsvp` | This member could book now (or join the waiting list) |
| `can_cancel` | This member has a booking they may give up |

## 4. Book and give up a place (*proposed*)

| Request | Result |
| --- | --- |
| `POST /api/v1/occurrences/:id/rsvp` | `201` with `{ "occurrence": <row> }` |
| `DELETE /api/v1/occurrences/:id/rsvp` | `200` with `{ "occurrence": <row> }` |

- No body: name and email come from the member. Use `RsvpService`, as the web does. No email
  confirmation step, because the member is already signed in.
- `409 conflict` when it is full, already booked, or closed. `403` when the member may not come.

When 1 to 4 are live, add `"member-tokens"` and `"rsvp"` to the capabilities.

## 5. Shared error shape

`/api/v1/occurrences` answers errors as `{"error": "text"}` and an empty `401`. New endpoints should use
the envelope the other two apps use. The app copes with both.

## 6. Useful later

- **Following events.** `POST` and `DELETE /api/v1/occurrences/:id/favorite`, and `following` on each row.
  Reminders are kept on the phone today, so they do not appear on the website or on a second device.
- **Changes for push.** When an event is cancelled, postponed or moved, tell member-zone who follows it or
  has a place ([Push, step 2](member-zone.md#7-push-notifications)).
- `postponed_until` and `relocated_to` as separate fields next to `status_text`.
