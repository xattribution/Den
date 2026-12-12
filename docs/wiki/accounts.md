[Handbook](README.md) / Accounts

# Register, join and leave

## As a tester

**Starting a household** — Open the account site in a private browser profile on your own device. Choose **Create a parent account with a pilot code**. Select your age group, enter the code, review the documents and choose Apple or Google. Only invited adults may register. Use **Start family**, follow setup, then add one fictional chore. Return through the same provider. A different provider with the same email is a different identity, including Apple relay addresses.

**Joining a household** — Open the family's device invitation directly. A pilot code creates a portal account. A device invitation is separate and may require parent approval. Confirm the intended device with the parent outside Den. Don't forward the link. Test with an adult using fictional profiles only.

**Leaving** — In Settings choose **Privacy and data** in the hosted parent build or go to the account site's /privacy. Download your JSON before deletion. For an unused account, sign out and back in, expand the immediate deletion option and type DELETE. The session must be less than five minutes old. Provider single sign-on may reuse an existing browser login. This is a session freshness check, not proof of a new password or second factor.

If the option is absent, submit a deletion request. For lost access use /delete-account and contact the published operator directly. Subscription cancellation, account deletion, device removal and shared household erasure have different effects. Cancel recurring charges through billing and review connected devices in Family. Ask support for help if either is inaccessible.

## Operator setup

The portal requires the following configuration even when enrollment is paused. Never invent a contact or publish a placeholder policy.

| Variable | Value |
| --- | --- |
| DEN_CONTROLLER | Operator's actual legal identity |
| DEN_PRIVACY_EMAIL | Monitored rights mailbox |
| DEN_TERMS_URL, DEN_PRIVACY_URL | Public HTTPS links to approved, accessible documents with immutable versioned paths |
| DEN_POLICY_VERSION | Joint revision of both documents, 1–64 letters, digits, periods, underscores or hyphens |
| DEN_PILOT_DIGESTS | Optional comma-separated, unpadded base64url SHA-256 digests. Empty closes registration. Remove retired digests on rotation. |

Generate a separate code for each adult in a private terminal. Avoid shell logging and CI. Give only the first line to the tester through a secure channel and put only the second in configuration.

```sh
python3 - <<'PY'
import base64, hashlib, secrets
code = secrets.token_urlsafe(32)
print(code)
print(base64.urlsafe_b64encode(hashlib.sha256(code.encode()).digest()).decode().rstrip('='))
PY
```

Restart after configuration changes. The pilot has no code distribution service, identity binding or automatic code expiration. Set a short issuance window and remove unused codes. Retired codes must never be reissued. Clearing the list prevents new registrations, including in-flight callbacks after restart. Returning sign-in continues. A spent code may still display the form while its digest is configured.

## Registration contract

```mermaid
sequenceDiagram
  participant B as Browser
  participant P as Portal
  participant I as Identity provider
  participant D as SQLite
  B->>P: Register by same-origin POST or sign in by GET
  P->>D: Store nonce, browser digest, PKCE and optional registration
  P-->>B: Redirect with state and secure flow cookie
  B->>I: Authorize
  I-->>B: Return code and state
  B->>P: Callback from initiating browser
  P->>D: Consume unexpired flow
  P->>I: Exchange and verify identity
  alt Existing provider and subject
    P->>D: Refresh verified email and issue session
  else Valid current registration
    P->>D: Spend digest, insert user, receipt and session atomically
  else Unknown or stale
    P-->>B: Refuse creation
  end
```

The registration POST checks origin, declared adult band, two explicit acknowledgements, revision and code before starting provider login. Registration is linked to that browser's ten-minute flow. A successful new account records the version, links and submission timestamp. Keep immutable copies externally. Older accounts may have no receipt. A policy revision does not collect new acceptance from existing users. A receipt records terms and notice presentation only. It cannot authorize optional processing.

A failed exchange consumes the flow. Start again. Concurrent attempts with the same invitation can create at most one account. Successful sign-in to an existing account does not spend a code. A returning sign-in can still reach an identity provider without this registration form. The pilot therefore needs separate controls for access before sign-in.

[Registration validation](../../packages/den_cloud/lib/enrollment.dart) · [Portal routes](../../packages/den_cloud/lib/portal.dart) · [Transactions](../../packages/den_cloud/lib/store.dart)
