# Den family product review

See [the follow-up implementation and test plan](experience.md) for changes since this review.

**Keep the four tabs, Flutter, Dart and the local-first hub.** The strongest feature is that a child can finish a job and a parent can add milk without waiting for the network. The biggest design burden is making the parent understand which person, household, list, store or device an action will affect. Put the destination beside the action. Save networking choices for whoever hosts Den.

This review covers the source at `60d5720` and the changes on this branch. It combines code inspection, phone and tablet screenshots, automated checks and a [six-product comparison](family-benchmark.md). The usability targets below are proposals. No household has been observed using this build.

## What a family can do on this branch

| Need | Implemented path | Limit or next test |
| --- | --- | --- |
| Set up tomorrow morning with one hand | Chores → New chore → Routines. Choose school morning, after school, after dinner, room cleanup or bedtime. Change steps, owner, time and stars before saving. Tap the picture beside the title to change it. | A routine is a starting checklist, with no automatic schedule. Try setting up two siblings, each with an independent completion. |
| Know who actually goes next | Take turns shows up to three scheduled dates and owners. Editing unrelated details preserves custom recurrence rules. | Daily and weekly rotations still advance with the calendar. A chore every two days may always go to the same child. Add an opt-in “Each time it’s due” based on scheduled occurrences, with an explicit cutover date. Preserve past owners and awards. |
| Help a pre-reader do their part | Kid mode shows the child's portion of a split job. Speech skips finished steps. A child can finish their part while the family job remains open. | Verify the wording with stars disabled and two kids sharing a tablet. Keep spoken feedback optional. |
| Shop at two stores | Lists → Groceries → select a store. Still need hides checked items. The pencil edits quantity and store. Clear checked matches the active store and offers Undo. | Store batches are capped at 100 IDs. Two phones offline can still add the same thing. Offer to combine matching items after sync only when the shopper confirms quantities and units. |
| Put milk on the right list | Implicit grocery destinations exclude incoming and restricted lists. Today reports what was added and what was already there. | If a family has two regular shopping lists, give them a named default instead of relying on pinned order. |
| Invite a sitter or second parent | Family → Invite someone → Add someone. A sitter can have a last day. Parent and sitter invitations start with approval. Switching names preserves already sent links and discards stale responses. | Test two simultaneous invitations across a slow network, then withdraw one. A guest typed on a seating chart never gets an invitation. |
| Let another household help | Family → Share with another family. From a list’s More menu, Send a copy sends text. Share live opens just that list’s Off, See and Change controls for linked families. | The entire other household receives the grant. Copies cannot be recalled. Inspect existing grants before rollout. Clearing old list permissions prevents them resuming if a list becomes family-visible again. Calendar access includes notes and locations. |
| Set places without making accounts | Family → Seating chart → Add table. Parents can name multiple tables, fill seats, swap people by selecting someone already seated, add guests, leave gaps and rotate one place. Everyone in the family can view the chart. | A table has 2–24 side seats and optional head and foot seats. Named tables are independent reusable plans. Someone can sit at different tables. Simultaneous offline edits to one table resolve as one complete arrangement. |

## Screen critique

- **Today** should keep answering “what needs me now?” Keep approvals and rides ahead of configuration. Give a parent who has just added groceries a visible list name and a way to undo. Test a morning with two households, several overdue jobs and a school pickup before adding another permanent section.
- **Family** mixes person settings with family-wide tasks. On a small phone a long permissions panel pushes invitations, sharing and seating below the fold. Test a compact family actions menu beside the title and open advanced access settings from the selected person. Avoid a fifth tab for occasional tasks.
- **Chores** had a wall of pictures before the owner. The compact chooser returns that space to the actual schedule. Next, test “Each person” alongside “Anyone” and “Take turns.” Each child needs their own completion, approval and Undo. Separate records or an occurrence key including the member are required. A second name on one shared checkbox would lose credit.
- **Shopping** benefits from two distinct states. Stable rows with crossed-off items let a parent spot mistakes. Still need gives a shorter list in the aisle. At phone width the store strip can scroll past the edge. Test how easily a first-time shopper finds the third store. Add aisle order only if backtracking is frequent.
- **Seating** uses familiar avatars and numbers, with one tap per seat to open the choices. Start with family meals. Before adding a floor plan, test which physical reference matters, such as a door or window, and whether one high chair should stay fixed when rotating. An event with simultaneous tables would need one roster across all tables. The current reusable plans intentionally allow the same person at breakfast and dinner.

| New chore | Seating | Sharing |
| --- | --- | --- |
| ![Compact chore editor](../app/test/goldens/chores_editor_new_phone.png) | ![Family kitchen seating](../app/test/goldens/seating_phone.png) | ![Copy or share live](../app/test/goldens/lists_menu_phone.png) |

## Architecture and release order

1. **Before using real family data**, back up and restore to a separate hub. Upgrade hub and clients together for snapshot format 9. Older engines reject seating fields. Audit previous linked-family permissions. The new hub filters restricted lists in both directions, but cannot recall any previously copied content.
2. **Before an iPhone pilot**, reproduce the engine lock handoff and key migration failure cases in the [technical review](mobile-architecture-review.md). A stalled writer and an interrupted key migration could each put unsynced work at risk. These are source-level findings, with no confirmed production loss. Sign both targets, test discovery with local network permission denied, suspend the app and verify foreground reconciliation. Do not promise immediate background delivery.
3. **During a pilot**, compare the [household trial](family-benchmark.md) against the previous version. Record task completion, wrong-recipient decisions, accidental removals, time to first synced edit and the point where help was needed. Use fictional data. A wrong recipient or a lost completion blocks rollout even when average times improve.
4. **After the pilot**, prioritize fair per-occurrence turns and per-person routines. Then consider fixed seats, aisle ordering and a lightweight hosted onboarding option. Keep one signed data model regardless of who hosts it.

### Where to simplify the code

Keep the app → actions → engine contract and its coverage tests. The 4,600-line engine facade in `packages/den_core/lib/src/den.dart` is the largest maintenance risk when changing unrelated features. Extract pure grocery selection, schedule calculations and record validation first. Keep the write lock, signature generation, ordering and Undo together. Split the event details page by ride coordination, attendance and recurrence when those areas next change. Make the chore editor's recurrence adapter the sole place to convert between editor choices and engine rules. Avoid a simultaneous state-management migration.

Keep a stable HTTPS hub for ordinary invites. Private Tailscale access is a good deployment choice for families that already use it. A temporary phone endpoint cannot run scheduled imports, keep a shared calendar up to date or reliably accept another household's changes while the phone sleeps. This branch tries saved sync endpoints before local discovery, then retains nearby and relay fallback. HTTP helper calls can still wait on discovery. Measure the signed handshake separately from rendering Today.
