[Handbook](README.md) / Operations

# Run and verify the pilot

Follow the [deployment guide](../cloud-pilot.md) and [registration configuration](accounts.md). Keep the portal and all tenant routes on an isolated staging network. Only the intended adult testers should be able to access either. Serve the approved policy documents and support instructions separately so people who lose access still have a contact.

## Upgrade from the earlier cloud branch

1. Stop new placements. Take a consistent SQLite backup including pending WAL changes and separate snapshots of household storage, identities and configuration. Verify an isolated restore. Protect backups as sensitive data.
2. Deploy updated hubs first. Check the authenticated loopback health and lookup endpoints. Block external access to host administration and the portal's internal permit endpoint. Suppress URL, query, cookie, body and authorization logging at every proxy.
3. Set controller, mailbox and document variables. Start with no pilot digests. Deploy the portal. Startup adds tables and indexes, then prunes expired state and prior-month usage. Preserve any legally required accounting evidence separately before upgrading.
4. Verify an existing account, denied new registration, both public help pages, one pilot code, one family creation and reopening, a deliberately interrupted payment and a privacy request. Never use real child data.
5. To pause registration, remove all digests and restart the account service. To pause access, restrict the tester gateway too. Existing sessions and family devices are separate. Avoid rolling back to a binary that auto-creates users on sign-in. Restore only in isolation and reconcile deletions before reconnecting.

## Reproducible checks

Run from the repository root with the project Flutter/Dart SDK and dependencies resolved. The cloud package uses system SQLite. Linux needs the libsqlite3.so linker name. Use isolated test credentials.

```sh
(
  set -e
  cd packages/den_cloud
  dart pub get
  dart analyze
  dart test -r expanded
  dart build cli
)
(
  set -e
  cd packages/den_hub
  dart pub get
  dart analyze
  dart test -j 2 test/host_routing_test.dart test/host_isolation_test.dart test/assistant_test.dart test/capture_test.dart
  DEN_MANAGED=1 DEN_MODEL_PROVIDER=anthropic DEN_MODEL_KEY=test dart test test/assistant_test.dart
)
(
  set -e
  cd app
  flutter pub get
  dart analyze
  flutter test --no-pub -j 2 test/screens/settings_test.dart test/screens/family_controls_test.dart test/screens/onboarding_test.dart test/screens/assistant_test.dart test/screens/capture_test.dart
)
```

The [cloud tests](../../packages/den_cloud/test/cloud_test.dart) exercise SQLite, a loopback host, request validation, mocked payments and deployment decisions. The [managed assistant test](../../packages/den_hub/test/assistant_test.dart) checks denial before provider traffic. Neither substitutes for live protocol tests.

## Staging acceptance

| Exercise | Passing result |
| --- | --- |
| New adult and returning parent on Safari and Android | A stale policy or invalid code creates no user. Google GET and Apple form POST complete in the initiating browser. Wrong provider and matching email cannot merge identities. |
| Invite and recovery | A revoked or expired link cannot join. The intended test device requires approval. Support cannot bypass family keys. |
| Two synthetic households | The other family never appears in downloads, lookups for the first origin, model replies or unauthorized shares. An identity mismatch blocks reopening. |
| Billing and credits | Verify trial, payment failure, cancellation, refund, duplicate event and month boundary. A redirect cannot grant paid access. |
| Capacity and outage | Measure p95 sync latency, memory per active tenant, socket count, placement error rate and recovery time. Test a drained node, unavailable control plane and failed deployment before enabling automation. |
| Rights and incident drills | Verify the [data procedure](data.md), mailbox coverage, secure response and restored-backup behavior. Record failed steps as blockers. |

## Escalation

**Rights requests.** Assign a responsible person immediately. For applicable GDPR rights under Articles 15–22, respond without undue delay and ordinarily within one calendar month of receipt. Where permitted for complexity or volume, up to two additional months may be available. Inform the requester of the extension and reasons within the first month. Track the local statutory date separately from the portal's age in days. See [Article 12](https://eur-lex.europa.eu/eli/reg/2016/679/oj/eng/).

**Suspected disclosure.** Record awareness time in UTC. Contain affected routes or shares, isolate the node, rotate affected credentials and preserve limited evidence securely. Identify affected children, families, data categories, providers, recipients and potential harms. Notify the incident lead and privacy counsel immediately. Assess each territory and provider contract. Document the decision even when no notice is sent.

For a GDPR-covered breach, a processor informs the controller without undue delay. A controller generally notifies the competent authority without undue delay and where feasible within 72 hours of awareness unless risk to rights and freedoms is unlikely. Explain delays and provide phased updates where needed. Assess individual notice without undue delay for likely high risk and any exceptions under [Articles 33–34](https://eur-lex.europa.eu/eli/reg/2016/679/oj/eng/). Other deadlines may be shorter. Validate containment and restoration before reopening.
