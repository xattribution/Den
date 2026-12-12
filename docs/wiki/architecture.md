[Handbook](README.md) / Architecture

# One hosted service, separate family boundaries

Keep Dart and Flutter. The signed family model, sync and client behavior already share them. Introduce another language only for a measured gap. Keep ordinary HTTPS as the public transport. Private networking such as Tailscale can protect operator access and self-hosted hubs. A caregiver joining from a link should never have to join an operator's network.

## Running pilot

```mermaid
flowchart TD
  Browser["Parent browser"] --> Portal["Account service"]
  Portal --> Identity["Apple or Google"]
  Portal --> Payments["Stripe"]
  Portal --> DB["SQLite"]
  Portal -->|"Loopback provisioning"| Host["Den host"]
  Host --> A["Household A hub"]
  Host --> B["Household B hub"]
  Device["Approved devices"] -->|"Signed sync"| A
  A -->|"Paid feature check"| Portal
  A -->|"Optional"| Vendors["Model and invitation providers"]
  A <-->|"Explicit share"| B
```

The **control plane** handles who pays, where a family lives and which paid features it can use. The **family plane** handles device signatures, roles, household history and sync. The portal does not need a copy of the chore list. A hosting operator with infrastructure access can read family content. Never promise end-to-end secrecy on that basis.

| Boundary | Implementation | Important invariant |
| --- | --- | --- |
| Sign-in | [Portal](../../packages/den_cloud/lib/portal.dart) · [OIDC](../../packages/den_hub/lib/src/oidc.dart) | Match provider and subject. Never merge users by email. A portal login cannot authorize a family device. |
| Placement | [Store](../../packages/den_cloud/lib/store.dart) · [Fleet](../../packages/den_cloud/lib/services.dart) | Check online capacity, reserve atomically by owner and request, open the assigned origin, then pin the returned hub device. A retry reuses the reservation. |
| Host administration | [Host](../../packages/den_hub/lib/src/host.dart) | Local secret required. Health returns one boolean. Lookup returns one origin or an absent/waiting state. Existing CLI credentials remain broad. |
| Family authority | [Device checks](../../packages/den_hub/lib/src/device_auth.dart) · [Managed access](../../packages/den_hub/lib/src/managed.dart) | An entitlement permits a feature. Family permissions still decide who can act. |
| AI and capture | [Assistant](../../packages/den_hub/lib/src/assistant.dart) · [Reader](../../packages/den_hub/lib/src/capture.dart) | Hosted Ask requires a parent on their personal device and enabled family policy. Hub capture is unavailable in managed mode, including the reader shared with MCP. Local input, speech services and parent-submitted content require separate review. |
| Billing | [Services](../../packages/den_cloud/lib/services.dart) · [Scheduler](../../packages/den_cloud/bin/den_cloud.dart) | A browser redirect cannot grant Plus. Read Stripe server-side. The portal checks periodically and on return. Failed attempts can leave remote records. |

### Failure cases that inform the design

- An account service outage blocks new placements and paid checks. Already paired devices can retain local work. Test actual offline recovery before promising availability.
- A reservation commits before the host responds. On uncertainty, retry opening that reservation. If a pinned family disappears, investigate its original log. Creating an empty replacement would conceal data loss.
- An operator can drain a node without moving its families. Capacity is based on reservations, so abandoned reservations also consume slots. Never free them from age alone.
- Cross-family sharing creates another copy of information. Ending the relationship must remain available after downgrade. Revocation does not retract screenshots or prior exports.

## How to grow it

| Structure | Why choose it | Decision |
| --- | --- | --- |
| One process and database for every feature | Low initial overhead, but shared failure and very broad data access | Keep a modular account service and separate family logs through the pilot. |
| Dedicated infrastructure per household | Stronger operational separation, high idle overhead and many upgrades | Reserve for exceptional isolation needs or private hosting. |
| Regional groups of hubs with shared account coordination | Limits the scope of a node failure and permits repeatable rollouts | Target for hosted Den once restore and migration are proven. |

Use [AWS SaaS isolation patterns](https://docs.aws.amazon.com/wellarchitected/latest/saas-lens/full-stack-isolation.html) and [Azure deployment stamps](https://learn.microsoft.com/en-us/azure/architecture/patterns/deployment-stamp) as design references. A stamp is a repeatable group of compute, storage and routing resources. Today's loopback processes share a machine and failure domain. They are not independent regions.

1. **Before a second machine**, replace the CLI secret with a mutually authenticated node agent. Give it only health, reserve and open operations scoped to its node. Send opaque placement IDs with expiry and idempotency keys. Report aggregate capacity and versions. Never expose the host CLI at the edge.
2. **Before multiple account writers**, move account tables to managed PostgreSQL. Enforce unique provider identities, unique owner/request pairs and transactional capacity reservations. Enforce tenant keys in queries and database policies with separate operator roles. Keep family content outside the billing database. Use a transactional outbox for pending provisioning, privacy and billing work.
3. **Before taking payments**, verify [Stripe webhook signatures](https://docs.stripe.com/webhooks) on the raw body, persist event IDs once, acknowledge durable receipt, then reconcile the latest subscription state asynchronously. Handle duplicates, reordered events, pagination, timeouts and refund reconciliation. Keep a periodic repair pass. Test customer creation and checkout retries across a crash.
4. **Before adding regions**, pin each household to an approved region, including backup replicas. Drain placements before migration. Freeze writes briefly, copy an encrypted snapshot, verify identity and log continuity, switch routing, then exercise rollback. Keep one authoritative writer. Gate changes on measured memory, active connections, sync latency, queue age and restore time.

## iPhone path

Reuse Flutter screens and signed family storage. Prove Keychain persistence, device recovery after reinstall, background sync limits, passkeys, universal links, native sign-in and store purchase restoration on devices. Use one-time handoff credentials scoped to the target device. Never put portal cookies into family URLs. The current hosted web checkout and external-browser handoff are pilot behavior. See the [mobile review](../mobile-architecture-review.md).
