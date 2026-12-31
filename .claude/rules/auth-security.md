# Sign-in and security

- OIDC authorization code flow with PKCE (S256), as a public client, through AppAuth and the system
  browser sheet. Never an embedded web view, a password field, or a client secret.
- The browser session is ephemeral, so signing out on a shared device really signs out.
- Only the issuer, client ID, redirect URI and scopes are configured. Endpoints come from discovery.
- Tokens live in the Keychain, `AfterFirstUnlockThisDeviceOnly`, never synced, never in
  `UserDefaults`, logs, crash reports or URLs.
- One actor (`SessionTokens`) owns refresh. Concurrent callers share one refresh, so a rotated
  refresh token is never spent twice.
- `invalid_grant` ends the session and asks for sign-in once. A network failure does not end it.
- Tokens are sent only to services in `space.json` marked `member-tokens`, over HTTPS, and never
  follow a redirect to another host.
- Sign-out revokes the refresh token, then clears Keychain, cache, scheduled notifications.
- ID token claims are for display only. Permissions come from backends.
- The on-disk cache holds no tokens and uses file protection.
- Log with `os.Logger`; anything about a member is `.private`.
