# Set up sign-in with Authentik

The app signs in as a public OpenID Connect client. You need one provider and one application.
Use your staging Authentik first if you have one.

## With the blueprint

1. Open `docs/authentik-blueprint.yaml` and check the four values under `context`:
   - `redirect_uri`: your brand's URL scheme followed by `:/oauth/callback`. It must match
     `identity.redirectURI` in `space.json` exactly.
   - `client_id`: must match `identity.clientID` in `space.json`.
   - `members_group`: the exact name of the Authentik group whose members may sign in.
   - `signing_key`: the name of a certificate-key pair under **System → Certificates**.
2. In the Authentik admin interface, go to **Flows and Stages → Flow Importer** if you only want to
   test the file, or **Customization → Blueprints → Create** to install it. Paste the contents.
3. Check that the blueprint's status is **Successful**. If the group or key name is wrong, the import
   fails and changes nothing. That is deliberate: without the group, anyone with an account could sign in.
4. Open `https://<authentik>/application/o/member-app/.well-known/openid-configuration` in a browser.
   You should see JSON. Its `issuer` must match `identity.issuer` in `space.json`, including the last `/`.

## By hand

Create an **OAuth2/OpenID Provider**:

| Setting | Value |
| --- | --- |
| Client type | Public |
| Client ID | the same as in `space.json` |
| Redirect URI | strict, `<your URL scheme>:/oauth/callback` |
| Signing key | any RSA or EC key. Without one, backends cannot check tokens |
| Access token validity | `minutes=10` |
| Refresh token validity | `days=30` |
| Scopes | openid, email, profile, offline_access |
| Subject mode | the same as your backends' existing providers |
| Issuer mode | Each provider has a different issuer |

Then create an **Application** with the slug `member-app` using that provider, and bind your members
group to it.

## Why these values

- **Subject mode** must match the providers your web apps already use. Backends find the member by
  this value, so a different mode would make every member a stranger.
- **Short access tokens** mean a member who is removed loses access within 10 minutes.
- **`offline_access`** gives the app a refresh token, so members stay signed in.

## If sign-in does not work

| What you see | Likely cause |
| --- | --- |
| "The sign-in service could not be reached" | The issuer address is wrong, or the provider does not exist yet. Try step 4 |
| Authentik shows "Redirect URI Error" | The redirect URI differs from `space.json`. It must match exactly |
| "Did not accept this account" | The member is not in the bound group |
| Signed out after a few minutes | The `offline_access` scope is missing from the provider |
