# What the app needs from each backend

Each page lists what a backend must add for the app, in the order that unlocks the most. The app
already has the screens. They stay hidden until you switch on the matching capability in `space.json`.

| Backend | Page | State |
| --- | --- | --- |
| event-manager | [event-manager.md](event-manager.md) | Public events work today. Member features need tokens |
| prusa-print-history | [prusa-print-history.md](prusa-print-history.md) | Everything except tokens is ready |
| member-zone | [member-zone.md](member-zone.md) | Parking is ready apart from tokens. The rest is new |

## Suggested order

1. Token acceptance (below) in **prusa-print-history**. One change, and all printer features work.
2. The same in **member-zone**. Parking permits work, then membership and messages.
3. The same in **event-manager**, with RSVP.
4. Push notifications in member-zone.

The shapes marked *proposed* are what the app decodes now. Changing one is fine: change the page, the
model and its fixture together.

## Shared change: accept Authentik access tokens

Today each API takes only tokens it issued itself. The app has one access token from Authentik and
sends it to each service. Existing tokens keep working for scripts and kiosks.

`Authorization: Bearer <token>`: if it starts with the service's own prefix (`mz_`, `pph_`), do what
you do now. Otherwise treat it as a JWT, and accept it only if **all** of these hold:

| Check | Value |
| --- | --- |
| Signature | A key from Authentik's JWKS. Allow only the algorithms you expect (`RS256`, `ES256`). Never `none` or `HS256` |
| `iss` | Exactly the configured issuer, such as `https://auth.example.org/application/o/member-app/` |
| `aud` | Contains the app's client ID, such as `hackerspace-member-app` |
| `exp`, `nbf` | Current, with at most 30 seconds of leeway |
| `sub` | Matches a user, and that user may sign in now (active, not banned) |

Any failure is the same `401` you already send, with the reason only in the log.

Configuration:

```bash
MOBILE_OIDC_ISSUER=https://auth.example.org/application/o/member-app/
MOBILE_OIDC_CLIENT_ID=hackerspace-member-app
# Unset: JWTs are refused, as today.
```

A sketch for Rails with the `jwt` gem:

```ruby
class OidcAccessToken
  LEEWAY = 30

  # Returns the verified claims, or nil.
  def self.verify(raw)
    issuer = ENV['MOBILE_OIDC_ISSUER'].presence or return
    claims, = JWT.decode(
      raw, nil, true,
      algorithms: %w[RS256 ES256], jwks: method(:jwks),
      iss: issuer, verify_iss: true,
      aud: ENV.fetch('MOBILE_OIDC_CLIENT_ID'), verify_aud: true,
      leeway: LEEWAY, required_claims: %w[exp sub]
    )
    claims
  rescue JWT::DecodeError => e
    Rails.logger.info("[api] refused OIDC token: #{e.class}")
    nil
  end

  # The jwt gem asks again with `invalidate` when a key ID is unknown. Limit how often that reaches
  # Authentik, or anyone could make us fetch by sending made-up key IDs.
  def self.jwks(options)
    if options[:invalidate] && Rails.cache.write('oidc-jwks-retry', 1, expires_in: 5.minutes, unless_exist: true)
      Rails.cache.delete('oidc-jwks')
    end
    Rails.cache.fetch('oidc-jwks', expires_in: 1.hour) do
      JSON.parse(Net::HTTP.get(URI("#{ENV.fetch('MOBILE_OIDC_ISSUER')}jwks/")))
    end
  end
end
```

Points to settle in each app:

- **Finding the user.** `sub` equals the `uid` that OmniAuth stores only while every Authentik provider
  uses the same subject mode. Check that first. Do not fall back to matching by email.
- **Someone who has never opened the web app** has no user record. Answer `403` with code
  `account_not_ready` and a message saying to sign in on the website once, or create the record the way
  the web sign-in does.
- **What the token may do.** Exactly what the member may do for themselves. Do not grant admin or staff
  powers to app tokens until there is a reason to.
- **Rate limits** count per user, because there is no token record.
- **Tests:** wrong issuer, wrong audience, expired, `alg: none`, a key that is not in the JWKS, an
  inactive member, and a normal token.

When it is live, add `"member-tokens"` to the service's `capabilities`.

## Conventions the app relies on

The ones member-zone and prusa-print-history already follow: `/api/v1`, one error envelope
(`{ "error": { "code", "message", "details" } }`), ISO 8601 times, additive changes only, `429` with
`Retry-After`, and an `actions` object that says what this caller may do. `409` means someone else
changed it first; the app reloads and shows the new state.
