# Identity provider

Allein signs users in through one OpenID Connect provider. Register Allein there before the installation. You only need to know the [public address](README.md#access-from-outside) for that; nothing has to be running yet.

The result is the same for every provider:

| Value | Where it goes |
|---|---|
| Issuer | `oidc.issuer` |
| Client ID | `oidc.clientId` |
| Client secret | A Secret in the application namespace |

**The provider decides who may sign in.** Allein has no list of allowed users: everyone the provider lets through becomes a user. Restrict access at the provider, and do not use one where anyone can create an account.

## Microsoft Entra ID

In the [Microsoft Entra admin center](https://entra.microsoft.com/):

1. **App registrations › New registration.** Choose *Single tenant only*. Add a redirect URI of the type *Web*: `<publicUrl>/api/auth/callback`.
2. **Overview.** Note the *Application (client) ID* and the *Directory (tenant) ID*.
3. **Certificates & secrets › New client secret.** Copy the *Value*, which is shown only once. A secret is valid for at most 24 months. Nobody can sign in after it expires, so set a reminder.
4. **API permissions.** Add the delegated Microsoft Graph permissions `openid` and `profile`, then select *Grant admin consent*. Users cannot give this consent themselves once the next step is done.
5. **Enterprise applications › your application › Properties.** Set *Assignment required?* to *Yes*. Without it, everyone in the tenant can sign in.
6. **Users and groups.** Assign the people who may use Allein. Assigning groups needs Microsoft Entra ID P1 or P2, and members of nested groups are not included.

Then create the Secret and enter the values:

```sh
kubectl create secret generic allein-oidc -n allein --from-literal=clientSecret=<value>
```

```yaml
oidc:
  provider: entra
  issuer: https://login.microsoftonline.com/<tenant-id>/v2.0
  clientId: <client-id>
  existingSecret: allein-oidc
```

## Other providers

Set `oidc.provider` to `oidc`. Only Entra ID is tested in v1. The provider must support:

- discovery, at `<issuer>/.well-known/openid-configuration`;
- the authorization code flow with PKCE, for a client with a secret;
- a `sub` claim that never changes for a user.

## Changing the provider

A user is identified by [issuer and subject](../authentication.md#user-identity). After a change to another provider or tenant, everyone starts as a new user, without their earlier threads.
