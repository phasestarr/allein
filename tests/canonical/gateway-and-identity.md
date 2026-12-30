# Gateway and identity

Tested with a small gateway. The [single agent](../agent/gateway/gateway.py) uses a minimal version of it.

## Requests

- The harness sends its token as `X-Goog-Api-Key` for the Gemini API. For Vertex AI, a custom `Authorization` header is used.
- The Vertex AI path contains the project and location when both are configured.
- Only two operations occur: `streamGenerateContent` for the conversation, `generateContent` for images and web search.
- The provider accepted every request without changes, including compaction and restored conversations.
- Requests grow to tens of megabytes when images are attached.

| Request | Gateway |
|---|---|
| Unknown or expired run token | 403 |
| Other model, operation or project | 403 |
| Provider tool other than Google Search | 403 |

The harness stops at once on 403.

## Timing

- Half of all text requests sent their first byte within 4 seconds, including reasoning. The slowest took 155 seconds.
- Nothing arrives before the first token, so timeouts between the sandbox and the provider must allow several minutes of silence.

## Outside connections

A full run was traced in a container without network access. The harness connected only to the gateway. It looked up no other names and sent no telemetry.

## Gemini API

- The harness requests `/v1beta/models/<model>:streamGenerateContent`. The path contains no project or location.
- The run token arrives as `X-Goog-Api-Key`, and the gateway replaces it with the real key.
- Both default models have the same names as on Vertex AI.
- Commands, file tools, web search, image generation and viewing images all work. So does a conversation that is restored in a new container.
- The provider reports usage in the same fields, including cached tokens.

The harness stops at once on these errors and reports the provider's message:

| Situation | Provider's answer |
|---|---|
| Wrong key | 400, `API_KEY_INVALID` |
| No credit left | 402 |
| Gemini API not enabled in the key's project | 403, `SERVICE_DISABLED` |

## Workload Identity Federation

- Direct access works. The role is granted to the Kubernetes identity itself. **No Google service account and no key is needed.**
- The cluster was a local one that Google cannot reach. Its public keys were uploaded.
- Google refused a token from another service account in the same namespace: `rejected by the attribute condition`.

## Sign-in with Microsoft Entra ID

Tested with a small program in Go, a registration for one tenant and a real user. It asked for the scopes `openid profile email` and used the authorization code flow with PKCE and a client secret.

- The ID token contains `iss`, `sub`, `oid`, `tid`, `name`, `email` and `preferred_username` without any extra configuration.
- `iss` contains the tenant ID, the same value as `tid`. `sub` and `oid` are different.
- A second sign-in gave the same `iss` and `oid`. With `prompt=none` it needed no input.
- The ID token is valid for 65 minutes. There is no refresh token unless the app asks for one.

| Attempt | Result |
|---|---|
| Wrong client secret | `invalid_client`, `AADSTS7000215` |
| Using a code twice | `invalid_grant`, `AADSTS54005` |
| ID token checked for another application | Refused by the library |
