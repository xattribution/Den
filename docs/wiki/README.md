# Den handbook

**Release decision — private testing only.** The hosted build supports an invitation-only pilot for adult testers. Use synthetic household data and sandbox payments. A parent role in a household is a software permission. It proves neither identity, age nor guardianship. The pilot can still store children's information if someone enters it. Keep the entire environment behind a tester access gateway, including tenant origins and invitations.

| I want to… | Start here |
| --- | --- |
| Create an account, understand invites or leave | [Account walkthrough and registration configuration](accounts.md) |
| Understand what runs on a phone, a hub or the account service | [Architecture and scaling decisions](architecture.md) |
| See where records go and decide what to delete | [Data inventory and rights procedure](data.md) |
| Review child safety, regional requirements and remaining evidence | [Privacy release checklist](release.md) |
| Run a deployment, test recovery or handle a failure | [Operations and verification](operations.md) · [Environment and startup](../cloud-pilot.md) |

## Three different things called an account

1. A **portal account** signs in with Apple or Google. It owns a plan and shortcuts to hosted families. Its session cookie belongs on the account origin.
2. A **family member** has a role and permissions in a particular household. A child profile does not need Google, Apple or a subscription.
3. An **approved device** holds keys and a local copy. Removing a portal session leaves those keys in place. A user can be a member of another family without owning its billing account.

If a parent asks “delete me”, clarify which records are theirs without making them learn this model. Start the rights clock on receipt. Never delete a whole family's log to close one person's ticket.

## What to build next

1. Prove end-to-end removal, including restored backups, stale devices and downstream services. Test a separated household and an invited non-payer.
2. Choose initial launch markets, finish the child risk assessment, enforce age and parental authorization across all entry points, and approve the actual notices and vendor terms.
3. Replace machine-wide host credentials, add operator roles and strong authentication, queue payment events and prove recovery under load.
4. Open registration only after a recorded launch decision. Preserve a one-screen registration path with no server selection. Keep self-hosting under advanced setup.

These pages describe the branch beside them. Update the map, verification steps and retention table whenever a feature introduces a new data destination.
