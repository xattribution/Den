[Handbook](README.md) / Personal data

# Inventory and rights handling

This is a technical inventory for preparing the processing register and notices. Confirm actual providers, locations, controller roles, purposes, legal bases and retention before collecting real family data.

| System | Why data is there | Current lifecycle and gap |
| --- | --- | --- |
| Portal flows | Provider, nonce, PKCE verifier, browser digest, pending invitation digest and policy revision | Ten minutes maximum for use. Callback consumes the flow. Expired rows and dependent registrations are swept on startup and every 15 minutes while healthy. |
| Sessions | Hashed session ID, account, CSRF token, expiry | 24 hours, immediate logout or operator revocation. Expired rows use the same sweep. Browser flow and account cookies are distinct. |
| Account and receipt | Provider subject, email, plan, policy version, document URLs and registration time | Stored while account remains. No DOB or ID scan requested here. Used invitation hashes stay separate to prevent reuse. Retire digests with a reviewed rotation policy. |
| Homes and credits | Family URL, label, request and device IDs, node and monthly AI count | Home records persist. The count resets by UTC month. Prior months are swept. Do not use this counter as a financial ledger. |
| Jobs, audit and billing | Support history, operator actions, charge references, customer IDs and pending billing attempts | Manual retention review. No automatic expiry for these records. Require a reason, avoid personal details in free text, segregate legally required financial records. |
| Family hub and devices | Signed changes, member data, events, chores, rewards, shopping, seats, photos and relationships | Local and hosted copies can outlive portal sessions. Historical signed changes may retain older values. Correction in the UI is insufficient evidence of erasure. |
| External services | Identity, mail recipient and invitation link, payments, model prompts and tool results, optional device speech, shared feeds and connected clients | Actual destination depends on configuration. Obtain vendor terms, deletion proof, retention, training restrictions and transfer safeguards. Disable unapproved integrations. |
| Infrastructure | Reverse proxy, crash reports, logs, SQLite WAL, snapshots and backups | Operator-defined. Redact sensitive paths and bodies. Document expiry, access and how removals survive restore. SQL DELETE alone cannot demonstrate media sanitization. |

## Respond to a request

1. **Intake.** Check the mailbox and the portal queue every working day, with holiday coverage. Record the earliest receipt time, jurisdiction, secure return channel, request types, owner and statutory due date. Portal jobs deduplicate open requests by type. The admin screen shows the total and pages of 50 pending jobs, oldest first. Maintain a separate restricted case register and reconcile counts. Acknowledgement and deadline reminders are manual.
2. **Verify proportionately.** Use the signed-in account and appropriate proof of control for each affected family. Never demand passwords, child documents or invitation URLs by ordinary email. Include non-users mentioned in family data. Escalate contested guardianship or safety concerns before contacting another adult. Never disclose another family's existence casually.
3. **Scope.** Search by internal IDs in the portal, authorized household logs, share destinations, backups, vendors and support records. Separate the requester's data from other members' private information. The portal JSON includes sensitive account IDs and URLs. Deliver broader access or portability securely after review.
4. **Act.** For correction, amend the authoritative source and check sync. For restriction, objection or withdrawal, pause relevant optional processing and verify downstream changes. Opening a ticket does not apply that pause. For deletion, follow the procedure below. Record justified exceptions, recipients notified and follow-up dates.
5. **Respond.** Deliver the result through a verified channel. Explain any refusal, remaining records, expiry, complaint and appeal routes as applicable. Only then close the ticket with a case ID. The portal's “Review closed” means the ticket closed. It is not an erasure certificate.

## Deletion decision

**Unused portal account** — The immediate path requires an authenticated non-admin, valid origin and CSRF token, explicit confirmation and a recent session. It refuses homes, payment history reflected in the paid timestamp, a customer ID, recorded billing attempt, any support history or actions as an operator. It removes active portal records and sessions in one transaction. Check backups, identity provider grants and any obligations beyond this database separately. Older pilot records may predate billing attempt tracking.

**Linked account or child information** — Keep open until verified. Inventory shares, active subscriptions, pending refunds, devices and integration credentials. Resolve ownership and any need to preserve another member's access. Stop relevant processing, revoke access, coordinate cancellation and provider deletion, and segregate any required retention. Never edit a signed log in place. Design and verify a supported log rewrite or migration, device re-enrollment and replay prevention. Those capabilities still block public launch.

**Restore drill** — Seed two fictional households and an offline tablet. Export one person's data and verify unrelated details are absent. Remove the person, restore yesterday's snapshot in isolation, apply a restricted deletion record before accepting traffic, reconnect the stale tablet and verify the record cannot reappear through sync, search, feeds or AI. The deletion record and automatic restore filter are required future work. Preserve the failed drill as a release blocker until implemented.

Use case IDs in evidence. Keep personal data, support correspondence and real logs out of this repository.
