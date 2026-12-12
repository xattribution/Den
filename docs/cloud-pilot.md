# Den Cloud pilot

**Release status** — Web pilot code. No public service, prices, production DNS, payment account or app store approval is implied. Keep the existing self-hosted distribution independent.

## The experience

Read the [wiki](wiki/README.md) first. A new adult tester opens registration, enters their pilot code, reviews the policy documents and chooses Google or Apple. Returning sign-in cannot create an account. Stripe customer creation starts only when the user opens billing. Start family reserves a home on a server with room and redirects to the existing signed setup flow. The parent names the family and themselves once. The app retains its offline copy. Invitees open the link sent by a parent. They do not need billing accounts. Use the family’s passkey or a new invitation on a new device.

An account owns shortcuts and a plan. It does not hold the private keys to the household. A shortcut can be renamed independently. A Google identity and an Apple identity with the same email stay separate. Apple relay email works for hosted accounts. Changing sign-in providers or transferring family ownership requires a future proof-of-control flow. Login sessions last 24 hours. Signing out everywhere revokes web account sessions. Family device revocation is in Family.

| Pilot policy | Included |
| --- | --- |
| Free | Create one hosted family, ordinary family sync, chores, rewards, planning, shopping, invitations and recovery |
| Plus | Create up to five hosted families, cross-household sharing, API and MCP use, and one monthly AI allowance shared across the account |
| Downgrade | Keep existing families and content accessible. Block new excess families, paid calls and cross-family sync. Allow disconnecting shares. |
| Self-host | Existing private setup with household-supplied infrastructure and credentials. No portal needed. |

These are pilot defaults. The family cap lives in Store.reserve and the dashboard. No retail price is hardcoded. Each validated model request consumes one credit before forwarding, including follow-up tool calls and failed upstream attempts. The count resets on the UTC month boundary. Parent controls and the existing family spending cap still apply. Managed Ask requires a personal parent device. The hub capture reader is disabled on managed hosts. Stick to invented household information. Before selling credits, reconcile failed calls and display the remaining balance inside Ask. A family can still join other households by invite. The cap applies to hosted spaces created by the payer.

## Run on an isolated staging machine

Use a current project Dart SDK, system SQLite with the libsqlite3.so linker name available on Linux, the existing Den hub CLI, and the web assets built from this branch. The account service requires a private database directory. Keep credentials outside Git. Start with sandbox billing, synthetic adults and an email test domain.

1. Build the web client from app using the operator's HTTPS account origin with no trailing slash. Serve this build only on managed tenants. Private builds omit the define. Until native billing and callback handling are finished, use the browser for the pilot.

```sh
flutter build web --release --no-wasm-dry-run --csp --dart-define=FLUTTER_WEB_CANVASKIT_URL=canvaskit/ --dart-define=DEN_CLOUD_ORIGIN=https://accounts.example.com
```

2. Run one dedicated managed Den host per configured port. Keep the primary family address private and unused. Configure public posture, no multicast, TLS at a trusted reverse proxy and dedicated wildcard DNS per node. Never mix private installations into a managed host. A sample for one node follows.

```sh
DEN_MANAGED=1 DEN_PUBLIC=1 DEN_MDNS=0 den_hub serve --data /srv/den/east1 --host 127.0.0.1 --port 47733 --web /srv/den/web --trusted-proxies 127.0.0.1 --public-url https://reserved.example.com
```

3. Copy [nodes.example.json](../deploy/cloud/nodes.example.json) and keep only the first node for a single machine. Replace domains, data roots and capacities. The account process reads the host's rotating host/cli-secret and uses the existing loopback-only host API. Give it access only to that secret within each host directory. Both processes must use the same local network namespace. Upgrade the hub before the portal. The portal uses the new health and single-origin lookup routes. The separate host CLI list response still includes live setup codes. Keep that connection and the account database private. Never log authorization headers, invite links, callback parameters or setup URLs.

4. Set environment values in the appropriate service manager. Supply only the credentials a process uses.

| Process | Values |
| --- | --- |
| Both | DEN_CLOUD_TOKEN (random, at least 32 characters), DEN_CLOUD_PORT (default 9411) |
| Account | DEN_CLOUD_ORIGIN, DEN_CLOUD_DB (SQLite path), DEN_CLOUD_NODES (JSON path), DEN_CLOUD_CREDITS (monthly requests), DEN_CLOUD_ADMINS (comma-separated verified provider:subject pairs) |
| Account (required) | DEN_CONTROLLER, DEN_PRIVACY_EMAIL, DEN_TERMS_URL, DEN_PRIVACY_URL, DEN_POLICY_VERSION. See [registration](wiki/accounts.md) for formatting and pilot codes. |
| Account (optional) | DEN_PILOT_DIGESTS. Omit to close new registrations. |
| Google | GOOGLE_CLIENT_ID and GOOGLE_CLIENT_SECRET on the account service |
| Apple | APPLE_SERVICES_ID, APPLE_TEAM_ID, APPLE_KEY_ID and APPLE_KEY_FILE (private p8 path) on the account service |
| Web billing | STRIPE_SECRET and STRIPE_PRICE on the account service. Enable the customer portal and a recurring price. DEN_WEB_REFUNDS=1 separately enables full refunds. |
| Managed hubs | DEN_MANAGED=1, DEN_MODEL_PROVIDER (for example openai), DEN_MODEL_KEY, RESEND_API_KEY and DEN_INVITE_FROM (verified sender) |
| Optional deployment | DEN_DEPLOY_URL and DEN_DEPLOY_TOKEN (at least 32 characters) on the account service for standby nodes. DEN_AUTOSCALE=1 opts into deployment requests. |

Register the account site's /callback with each provider. The account site must accept Google's GET and Apple's form POST. The flow binds state, browser cookie, PKCE and nonce. Allow secure cookies. Configure at least one provider. Do not enable admin access by email. Before live use, require a second factor at the operator access gateway and restrict /admin, /operate, /refund-review and /refund-confirm to that gateway.

5. Run from packages/den_cloud and proxy HTTPS to its loopback port. Adapt the [routing example](../deploy/cloud/Caddyfile.example) for every deployed node. Add ingress rate limits and a body size limit. Block /internal from public traffic. Keep all hub administration private.

```sh
umask 077
dart pub get
dart analyze
dart test
dart build cli
./build/cli/linux_x64/bundle/bin/den_cloud
```

## Operations and failure modes

- **Capacity.** Placement chooses the least occupied responding node under its configured cap. Draining stops new placement, with no tenant moves. Retrying the same reservation uses the same address. A recorded hub device must match on reopen. Never repoint a live node at an empty disk.
- **Expansion.** A configured HTTPS operator endpoint receives a bearer-authenticated POST with JSON fields node and request, plus an Idempotency-Key. Map only preconfigured names to reviewed infrastructure templates. The endpoint must deduplicate and prepare storage, certificates, proxy routing and the host service. The account process must have local access to the new port and secret. Acknowledgement records requested status. A responding local host is required before placement. With automatic expansion enabled the service checks every two minutes at 80% allocation, one standby at a time. The code does not supply a cloud provider or provision arbitrary virtual machines. Verify public routing before exposing the node locally. A stuck request requires operator investigation.
- **Billing.** Stripe Checkout and customer portal sessions run on the web. Server reads of the configured subscription price and status drive entitlement refresh on billing return, startup and every 15 minutes. The redirect cannot grant access. A verified payment event pipeline and reconciliation at volume are still needed. No automatic grace period. Test cancellation, renewal, duplicate sessions and chargebacks before taking payments.
- **Support.** Administrators can revoke account sessions, grant or remove 30-day Plus promotions, drain servers and review tickets. Full Stripe refunds require an open ticket, matching customer, single matching paid invoice, verified charge, amount review and confirmation. The subscription remains active until separately changed. Verify pending or interrupted refunds in Stripe before closing a ticket. Never retry an uncertain payout by opening another ticket. Recovery and deletion tickets require manual fulfillment. Unused accounts may instead qualify for immediate portal-only removal in Privacy and data. Closing one does not reset a Google or Apple password or erase data. A locked-out parent needs an independent support channel.
- **Email.** The hosted invitation screen offers email only for invitations requiring approval. The hub validates a signed parent request and active invite slot before sending. Email discloses the link to the delivery provider. Test delivery, expiry, approval, revocation, bounce handling and suppression. Device approval remains required.
- **Availability.** One account service and SQLite database are a pilot constraint. If unavailable, paid operations fail closed. Ordinary device sync and local use remain independent. The host can read family content. Document this for parents. Back up the account database and household logs separately and exercise restores.

## Before general availability

Run a fresh signup on Safari and Android, join a second parent by email, test returning through a passkey and restore a household on an isolated host. Use actual staging Google and Apple callbacks, test the payment lifecycle, start a standby, simulate a full fleet, and verify no access across households. Measure memory, sync latency and file descriptors per active family before setting real capacities.

The native button currently hands off to the browser. Add system authentication sessions, app-bound return links with one-time device enrollment, native purchase and restore flows, store event verification, provider linking, and complete deletion and recovery processes before store submission. Do not distribute the current web checkout entry as native billing. Review [Apple's guidelines](https://developer.apple.com/app-store/review/guidelines/) and [Google Play payments policy](https://support.google.com/googleplay/android-developer/answer/9858738) for each storefront.

Move account coordination to a highly available transactional database and replace machine-wide CLI credentials with a narrowly scoped provisioning service before multi-region operation. Add operator roles and step-up authentication, abuse controls, spend alerts, an audit retention policy, device-level recovery drills and a privacy review for families with children. Resolve the outstanding [mobile durability findings](mobile-architecture-review.md).
