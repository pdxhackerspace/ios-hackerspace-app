# Services and capabilities

`services` in `space.json` says which backends you run and what each can really do. The app shows a
feature only when its capability is there, so switch one on after the backend has shipped it.

| Service | Capability | What it means |
| --- | --- | --- |
| any | `member-tokens` | Accepts access tokens from your identity provider. Every signed-in feature needs it |
| `events` | `public-events` | `GET /events.json` lists public events without sign-in |
| `events` | `rsvp` | Members can book and give up a place |
| `membership` | `membership` | Standing, dues, training and the "attention" list |
| `membership` | `parking` | A member's own parking permits and tickets |
| `membership` | `documents` | Documents shared with members |
| `membership` | `announcements` | News for all members |
| `membership` | `messages` | Reading, replying, and writing to a contact |
| `membership` | `push` | Registers devices and sends push notifications |

What each backend still has to add is in [api-requests](api-requests/README.md).

## Different software

`kind` names the software behind a service. To support another kind:

1. Make its answers fit the models in `Packages/SpaceKit/Sources/SpaceServices`. If its API already
   matches the contract in `docs/api-requests`, there is nothing to do.
2. Otherwise add an adapter there that fetches and converts, and choose it by `kind` in
   `AppModel.rebuild()`.
3. Add a fixture and a decoding test.

## Remote control

`controls` is listed as a feature but has no screen yet, because no backend offers it. When one does,
each action needs a permission the server grants, an explicit confirmation in the app, a clear result,
and a record of who did it.
