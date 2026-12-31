# member-zone

Reference used: `docs/contracts/member-zone.openapi.yaml`.

Every answer below is wrapped in `data`, as in the existing API. Everything under `/me` is about the
signed-in member.

**Fix first:** on 2026-12-31 the live `GET /api/v1/openapi.json` answered `500`.

## 1. Accept Authentik access tokens

See [the shared change](README.md#shared-change-accept-authentik-access-tokens).

- `users.authentik_id` holds the `sub`.
- `BaseController` asks the token record for scopes, holder and rate limit. An app token has no record, so
  it needs a small stand-in that answers `allows?`, `user`, `personal?` and an ID for the limiter.
- Give it the member's own scopes: `parking.own_permits`, and the ones added below. No staff scopes.
- A member whose membership has lapsed should still be able to sign in and see section 2, or the app
  cannot tell them why their key stopped working or how to pay. Return `403` for the rest.

With this alone, add `"member-tokens"` and `"parking"`. The app uses `GET`, `POST` and `PATCH
/me/parking/notices`, and `/close` and `/request_clearance`.

## 2. Membership: `GET /api/v1/me/membership` (*proposed*)

```json
{ "data": {
  "standing": "current_member",
  "standing_text": "Your membership is current",
  "has_access": true,
  "member_since": "2024-03-02T18:00:00Z",
  "plan_name": "Monthly member",
  "dues": {
    "text": "Your next payment of $60.00 is due in 5 days.",
    "due_at": "2027-01-05T08:00:00Z",
    "action_needed": false,
    "pay_url": "https://members.example.org/…"
  },
  "trainings": [
    { "id": 1, "topic": "Laser cutter", "trained_at": "2024-03-09T20:00:00Z", "paused": false }
  ]
} }
```

- `standing` is `membership_state`. The app shows `standing_text` and `dues.text` as sent, because the
  rules in the state machine should live in one place.
- Please write the texts neutrally, with the exact date and amount and the next step. No blame.
- `pay_url` is `null` when there is nothing to pay online. It opens in a browser sheet, which may ask the
  member to sign in.
- `member_since` and `plan_name` may be `null`.

## 3. What needs attention: `GET /api/v1/me/attention` (*proposed*)

`MemberDashboardBuilder` already works this out. Return its `attention_items`, most important first:

```json
{ "data": [
  { "id": "cash_payment_due", "tier": "important", "title": "Payment due soon",
    "detail": "Your next payment of $60.00 is due on Tuesday 5 January." }
] }
```

- `tier` is `urgent`, `important` or `housekeeping`. The app marks only `urgent` as needing action now, so
  keep it for things that cost the member something today.
- `id` picks where a tap goes: `unread_messages` opens messages and `parking_notices` opens parking. Any
  other opens the Membership tab. Keep IDs stable.

Add `"membership"` when 2 and 3 are live.

## 4. Messages and contacts (*proposed*)

| Request | Body or answer |
| --- | --- |
| `GET /api/v1/me/messages` | Received messages, newest first, paginated |
| `POST /api/v1/me/messages/:id/read` | `204`. Reading through `GET` does not mark as read |
| `GET /api/v1/me/contacts` | Who this member can write to |
| `POST /api/v1/me/messages` | `{ "contact_id", "subject", "body" }` or `{ "in_reply_to_id", "body" }`. `201` |

```json
{ "data": [ {
  "id": 71, "subject": "Laser cutter training", "body": "Plain text",
  "sender": { "id": 12, "name": "Sam" }, "sent_at": "2026-12-31T17:00:00Z", "read_at": null
} ] }
```

```json
{ "data": [
  { "id": "topic:4", "title": "Laser cutter trainers", "detail": "Questions, or asking for training" },
  { "id": "board", "title": "The board", "detail": "Membership, money, or a problem with a person" }
] }
```

- A contact is a **role**, not a person, so members need not know who does what and nobody's details are
  shown. `id` is text the server chooses.
- `Message` has one recipient today. Writing to a role needs a rule: a copy to each person, or a shared
  inbox. A shared inbox avoids three people answering, or nobody.
- Limit how many new messages a member can start, for example 10 an hour.

Add `"messages"`.

## 5. Documents (*proposed*)

| Request | Answer |
| --- | --- |
| `GET /api/v1/documents` | The documents this member may open |
| `GET /api/v1/documents/:id/download` | The file, not a redirect to another host |

```json
{ "data": [ {
  "id": 1, "title": "Laser cutter safety sheet", "topics": ["Laser cutter"],
  "filename": "laser-safety.pdf", "content_type": "application/pdf", "byte_size": 120400,
  "download_path": "/api/v1/documents/1/download", "updated_at": "2026-10-01T17:00:00Z"
} ] }
```

- Use `user_can_access_document?`, the rule the web download already has.
- The app refuses redirects to other hosts, so that a token is never sent to one. Stream the file, or proxy it.

Add `"documents"`.

## 6. Announcements: `GET /api/v1/announcements` (*proposed*)

Member Zone has nothing like this yet. (`Announcer` is about arrivals.) It needs a small model and a page
for staff to write one.

```json
{ "data": [ { "id": 31, "title": "Woodshop closed on Saturday 9 January", "body": "Plain text",
  "published_at": "2026-12-30T18:00:00Z" } ] }
```

- Newest first, only published ones, without expired ones. IDs must increase: the app uses them to know
  what is new.

Add `"announcements"`.

## 7. Push notifications (*proposed*)

Member Zone is the hub: it alone holds the Apple key and knows members' devices.

**Step 1: devices**

| Request | Body |
| --- | --- |
| `POST /api/v1/me/devices` | `{ "token": "<hex>", "platform": "ios", "environment": "sandbox" }`. The same token again updates it |
| `DELETE /api/v1/me/devices` | `{ "token": "<hex>" }`. Sent at sign-out. In the body, so the token is not logged with the address |

- `platform` is there because an Android app is planned.
- A token that moves to another member must leave the first one, or a shared phone shows the wrong person's news.

**Step 2: other apps ask the hub to send**

`POST /api/v1/notifications`, with a service-account token and a new scope `notifications.send`:

```json
{ "member_subs": ["<authentik sub>"], "category": "prints", "title": "Your print has finished",
  "body": "Big printer is ready for you to clear.", "path": "/printer/1", "collapse_id": "print-415" }
```

- Put `push` through `Notifications::DeliveryGate` as another `channel`, so existing opt-outs apply.
- `collapse_id` makes a newer notification replace the older one about the same thing.

**Step 3: sending**

- Use Apple's token-based (`.p8`) authentication. The key belongs to the Apple account that publishes the
  app and stays out of the database and the repository.
- Payload: `aps.alert.title`, `aps.alert.body`, and `path` at the top level (`/event/12`, `/printer/3`,
  `/messages`, `/parking`). Apply our wording rules: nothing personal or about money, because it can show on
  a locked screen.
- Delete a device when Apple answers `410`.

**In the app when this is ready:** add `"push"`, create an entitlements file with `aps-environment`, name it in
the brand's `APP_ENTITLEMENTS`, and hide the local background checks for the same categories so nothing
is sent twice.

## 8. Useful later

- Preferences: `GET` and `PATCH /api/v1/me/notification_preferences`, so the app and website show the same switches.
- Asking for training: `POST /api/v1/me/training_requests`.
- `ETag` on section 3, which the app reads most often.
