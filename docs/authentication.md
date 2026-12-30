# Authentication

Users sign in through an OpenID Connect provider. v1 supports and tests Microsoft Entra ID; the design allows others to be added. One deployment uses one provider.

## Sign-in

1. The browser is redirected to the provider, using the authorization code flow with PKCE.
2. The provider sends the browser back to `/api/auth/callback`. The API exchanges the code for an ID token, using its client secret, validates the token, and finds or creates the user.
3. The API creates a login session and sets its cookie.

Provider tokens never reach the browser. They are discarded after sign-in, because Allein does not call any provider API on the user's behalf.

The provider decides who may sign in. With Entra ID, the operator does this by assigning users or groups to the application.

## Login session

The cookie contains only a random identifier with no meaning of its own. The server stores a hash of it with the user and expiry times, so a login session can be ended at any moment.

- The cookie is `HttpOnly`, `Secure` and `SameSite=Lax`, and uses the `__Host-` prefix.
- Requests that change data must also carry a custom header and a matching origin, to prevent cross-site request forgery.
- A login session ends after 8 idle hours or 24 hours in total. Operators can change both.
- An open event stream does not count as activity.

Signing out, or an expired login session, does not affect active runs.

## User identity

A user is identified by two values from the ID token, the **issuer** and the **subject**. They never change. Email address and name can change, so they are never used for this.

Sign-in works the same way for every provider. Only the claim that serves as the subject differs, and a small module for each provider decides it:

| Provider | Issuer | Subject | Scopes |
|---|---|---|---|
| Microsoft Entra ID | `iss`, which contains the tenant ID | `oid`, the user's object ID | `openid profile`, because Entra ID sends `oid` [only with `profile`](https://learn.microsoft.com/en-us/entra/identity-platform/id-token-claims-reference) |
| Other OIDC providers | `iss` | `sub` | `openid` |

Entra ID needs its own rule because its `sub` value is different for every application registration. With `sub`, everyone would become a new user if the operator ever registered the application again.

Allein stores nothing else from the ID token, not even the name or email address. To find out who a user is, an operator looks up the subject at the provider.

### User ID and display name

At the first sign-in, the user gets a random **user ID** (UUIDv4). All of Allein's own data refers to it, and it never changes.

The interface shows the user ID as the user's name until they choose a **display name**. The display name is one of the [user's settings](data-model.md#user-data) and has no effect on identity: two users can choose the same one, and a user who removes it sees the user ID again.

## Authorization

There is one rule: a user can access only their own threads, runs and files. A request for someone else's data gets the same response as a request for data that does not exist.

v1 has no administrator role. See [Observability and administration](observability-and-administration.md).
