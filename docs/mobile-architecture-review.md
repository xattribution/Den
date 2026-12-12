# Den on phones and at home

Source review of revision `60d5720`. The recommendations below require device verification. This was a code and configuration review, with no signed build, battery measurements or live family data.

## Keep the shared engine and a small hub

The key requirement is simple. A child should be able to finish a chore while the parent is away. The parent should see the result later, even if the child's phone is asleep by then. A grocery list must survive a supermarket dead zone. A relative should receive only the list a parent selected.

Keep Flutter and Dart. The expensive part of a rewrite would be reproducing offline ordering, authorisation, time zones, recurrence, points and undo on each client. These rules already live in `packages/den_core` and `packages/den_actions`. Retain Swift and Kotlin for operating-system features. Add a second server language only after profiling shows a bottleneck that justifies a new deployment and protocol boundary.

- **On a phone** keep the local log and device identity per family. Signed changes and per-field conflict resolution allow independent edits to converge. Updating the same field concurrently still picks a winner. Two independently created records with the same name still have two IDs. A duplicate suggestion should offer a choice about quantities and units.
- **On an always-on hub** keep the approved replica, pairing, linked households, backups, calendar imports and web notifications. A hub can read family data. Treat its administrator and storage as trusted. A relay's narrower role is exchanging encrypted traffic. A VPN solves reachability. Neither automatically runs the hub's services.
- **In the interface** keep the technical choices in host setup. Each invited person should need one link or code. Show which household and role they are joining. Distinguish saved locally, received by the hub and shared with another household. Only claim delivery when there is evidence for that step. A live socket alone says nothing about the other family's last sync.

Evidence in [the protocol](../ARCHITECTURE.md), [the phone's connection manager](../app/lib/platform/sync/den_network.dart), [storage](../packages/den_core/lib/storage_io.dart) and [linked households](../packages/den_hub/lib/src/family_links.dart).

## Which connection should a family choose?

| Household | Recommended route | Tradeoff to explain once, during setup |
| --- | --- | --- |
| Relatives on ordinary phones, no network administrator | One stable HTTPS address for a managed or self-hosted hub. The existing installer offers a tunnel. | Easy invitations. The HTTPS endpoint needs application access controls and maintenance. A tunnel provider terminating TLS is a trust decision. |
| Family already using Tailscale | Keep the same hub behind private Tailscale access. Start with setup C in [hosting](hosting.md). Use P if home devices must connect without a VPN and an administrator can maintain DNS and firewall rules. | C requires Tailscale on every client. P also trusts designated home network addresses for reachability. Keep Den's own permissions in both. |
| No internet or intermittent WAN | LAN hub with existing local clients and a tested address fallback. Use HTTPS for browser deployment. | Away-from-home edits remain local until a route returns. A temporary phone pairing session is useful for setup but ends after 15 minutes in [local_io.dart](../app/lib/platform/sync/local_io.dart). |

[Tailscale Serve](https://tailscale.com/kb/1312/serve) can expose an existing service privately within a tailnet. [Funnel](https://tailscale.com/kb/1223/funnel) makes a service reachable publicly. Avoid embedding a public phone listener as the family's primary address. It adds a second account, native lifecycle code and a dependency on someone keeping a phone awake. For linked households, test that **at least one hub can reach the other**. Installing a VPN only on the parents' phones does not provide that route. Keep one stable browser origin across Wi-Fi and cellular so a new address does not look like a new device.

## Priorities before a larger pilot

1. **Protect pending offline work.** [EngineLock](../app/lib/platform/background/engine_lock.dart) treats a missed 1.5 second ping as a dead holder and allows forced takeover after 40 seconds even if a holder answers. [FileStorage](../packages/den_core/lib/storage_io.dart) serializes writes per instance. A stalled live holder could resume after a second writer opens the same log and both could allocate the same device counter. Reproduce with a deliberately paused isolate. Use a single writer or an ownership check enforced at commit time across engines. A busy foreground app should defer a refresh. Verify every change ID is unique after repeated handoffs.
2. **Make key migration recoverable.** [DeviceKeychain](../app/lib/platform/storage/device_keychain.dart) deletes the old entry before writing its replacement. If the write fails, returning the old value in memory masks a possible loss on restart. [Boot.open](../app/lib/platform/storage/boot.dart) clears mismatched local state in the foreground. Preserve the old key until an independently named replacement verifies, distinguish temporary read errors from missing keys and retain a recoverable log before destructive reset. Inject failures between each operation and cold-start with unsent work. Keep the background guard. Browser setup should use HTTPS because the plain HTTP fallback can store keys in page preferences.
3. **Reduce reconnect latency.** [DenNetwork.start](../app/lib/platform/sync/den_network.dart) waits for nearby discovery even with a known endpoint. The [discovery wrapper](../app/lib/platform/sync/local_io.dart) can wait five seconds and collapses errors to an empty list. Try the last approved address immediately. Run discovery as a fallback, retain the relay and cancel stale work on family switch. Measure time to first confirmed hub sync on Wi-Fi and cellular, with discovery intentionally stalled. Preserve device authentication on every route.
4. **Make sharing boundaries visible.** [FamilyLinks](../packages/den_hub/lib/src/family_links.dart) exchanges selected lists and the Everyone calendar, including event notes and locations. Preview these fields before sharing and default to the narrowest scope. Separate inviting a member, adding another household to the same phone and sharing resources with a separate household. Explain that ending a link cannot recall previously viewed information. Keep new features such as seating assignments out of cross-household exports by default.
5. **Measure before changing storage.** The native log is append-only JSON lines in application storage, distinct from encrypted backup archives. Snapshot opens still read log bytes. Benchmark cold start, memory, replay and snapshot verification with 10,000 and 100,000 changes across two families on a low-memory device. Inspect platform backup eligibility and file protection. Keep the signed history until a migration preserves revocations, late edits and restore semantics. Avoid discarding tombstones to shrink the log.

## Native iPhone release path

The [iOS runner](../app/ios/Runner/AppDelegate.swift), [share extension](../app/ios/ShareExtension), camera and calendar usage strings, notification setup and background registration already exist. [Capabilities](../app/lib/platform/capabilities.dart) correctly excludes iOS from hub hosting. [CI](../.github/workflows/ci.yml) specifies an unsigned release build on version tags. That is a compile check. It cannot validate provisioning, delivery, device permissions or wake behaviour.

| Gate | Action and acceptance check |
| --- | --- |
| Build and signing | Run an unsigned iOS build on native or dependency changes before tagging. On macOS sign both targets and provision their matching app group. Archive and distribute via [Flutter's TestFlight process](https://docs.flutter.dev/deployment/ios). Share a photo and PDF with Den closed, then verify one import and the intended household. |
| Discovery | [Info.plist](../app/ios/Runner/Info.plist) declares local network use and Bonjour. [den_net](../packages/den_net/lib/io.dart) uses multicast_dns. [Runner.entitlements](../app/ios/Runner/Runner.entitlements) contains the app group only. Apple's [TN3179](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy) requires an entitlement for raw UDP multicast. Prefer a native Bonjour browser for the declared service or obtain and provision the entitlement. Test on real hardware with permission granted and denied. The saved HTTPS route should still work remotely. |
| Invitations | Keep copy, paste and QR available for self-hosted domains. For a controlled invitation domain add [associated domains](https://developer.apple.com/documentation/xcode/supporting-associated-domains), the website association file and cold/warm routing. Verify expiry, wrong household, repeat taps and browser fallback. Avoid forwarding invitation secrets to a central logging service. |
| Reminders and freshness | [Background refresh](../app/lib/platform/background/background_refresh.dart) requests an hour and bounds connections individually. [Apple schedules the actual refresh and grants up to 30 seconds](https://developer.apple.com/documentation/backgroundtasks/choosing-background-strategies-for-your-app). Budget the full pass including log opening, calendars, reminders and disconnects. Clean up late connection completions. Reconcile on foreground return. Test with two families and a slow calendar. |
| Live changes | Existing [Web Push](../packages/den_hub/lib/src/push/push_service.dart) serves browsers. Native reminders cover already known work. For time-sensitive new assignments while closed, decide whether to add an opt-in APNs provider with per-device revocation, minimal payloads and no signing credentials in distributed clients. Keep refresh-on-open authoritative. Test locked, offline, revoked and denied-notification states and avoid duplicate alerts after moving from the web app. |

## Regression checklist

Run these from the repository root with compatible SDKs and resolved dependencies. They cover the existing contracts. Add the failure-injection and physical-device cases above before treating those risks as closed.

```sh
(cd packages/den_core && dart test test/convergence_test.dart test/replay_equivalence_test.dart test/revocation_test.dart test/family_links_test.dart)
(cd packages/den_net && dart test test/integration_test.dart test/rotation_test.dart test/recovery_test.dart)
(cd packages/den_hub && dart test test/family_links_test.dart test/restore_test.dart test/push_test.dart)
(cd app && flutter test test/background test/boot test/net test/reminders)
```

Finish with an end-to-end drill. Disconnect the children's device, complete a chore and restart it. Change a separate shopping item on a second device. Restore the route, confirm one award and both edits, then verify that a linked relative sees only the chosen list. Repeat after revoking that relative's access and restoring a backup to an isolated hub. Record the first failed step, elapsed sync time and device class without collecting names, invitation codes or household contents.
