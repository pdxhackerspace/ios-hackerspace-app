# Pinned API contracts

Copies of each backend's published API reference, as the app was built against them. When a
backend changes, copy the new file here in the same pull request as the app change, so the diff
shows what moved. Do not edit these by hand. All three backends are MIT licensed.

| File | Source | Commit |
| --- | --- | --- |
| member-zone.openapi.yaml | pdxhackerspace/member-zone docs/api/openapi.yaml | 4a49e30 |
| event-manager.md | pdxhackerspace/event-manager docs/EVENT_QUERY_API_PLAN.md | ee5828e |
| prusa-print-history.md | romkey/pdxhackerspace-prusa-print-history docs/api.md | 92693cd |

event-manager's public feed, `GET /events.json`, has no published reference. Its shape is
recorded by the fixture `events_public.json` in SpaceServices.
