# Den in a busy household

**Keep the visual design. Change where decisions happen.** A parent on the way out the door can already accept a ride from Today. A child can hear the jobs and check a picture. Give shopping and sharing the same immediacy. When an action affects someone else, show who and what will change before the tap.

This review compares Den at `60d5720` with vendors' published workflows. It uses source and committed [phone renders](../app/test/goldens/), including `today_phone_full`, `kid_board_phone`, `family_phone`, `chores_editor_turns_phone` and `lists_groceries_store_phone`. It is a baseline for evaluating changes. No family interviews or device trials were conducted.

## Which ideas earn space?

| Product evidence | Decision for Den |
| --- | --- |
| [Skylight](https://myskylight.com/how-to-manage-chores-and-family-tasks-with-skylight-calendar/) creates a separate job per selected person and supports time-of-day routines. | Distinguish “Each kid makes their own bed” from “Anyone can feed the dog” and “Take turns feeding the dog.” For **Each**, show the number of jobs before saving. Keep completion, stars and Undo independent per kid. |
| [Hearth](https://hearthdisplay.com/products/hearth-display) uses visual prompts for what comes next. | Keep Den's large tiles, spoken list and single celebration. For a multi-step job, speak the next unfinished step and show its picture. Test with stars disabled. A parent should be able to set up a school morning from one editable example using existing steps. |
| [Cozi](https://www.cozi.com/cozi-gold/) moves completed items down and highlights new ones in shopping mode. | Preserve Den's stable rows while someone reaches for the next checkbox. Offer a remaining-items view for long trips. Surface additions made by another shopper during this trip, including items above the visible area. |
| [AnyList](https://help.anylist.com/articles/getting-started/) groups groceries by category and [supports assigning stores](https://help.anylist.com/articles/feature-overview-item-details/). | Keep Den's store chips and quick entry. Try optional aisle ordering within a store only if families report backtracking. Preserve manual order and keep unclassified items visible. |
| [FamilyWall](https://support.familywall.com/en/support/solutions/articles/47001239525-share-your-additional-calendars-with-other-members) leaves added calendars private until shared. | Keep explicit grants. In the list menu separate “Send a copy” from “Share live” and show existing households with their access. Put the same permission editor behind Family and Lists. A copy cannot be withdrawn. |
| [PerfectTablePlan](https://www.perfecttableplan.com/help/410/windows/html/seat_assignment.htm) can lock people to seats. | Start with named tables, recognizable seats and tap-to-swap. Preserve empty seats for late arrivals. If families rotate dinner seats, let them fix a high chair before shuffling. Skip floor plans and automatic relationship scoring. |

## Three cases to resolve first

1. **Clearing one store.** The Target render shows one checked row and “Clear checked (3).” The filter lives in [ListContent](../app/lib/features/lists/widgets/list_content.dart), while [ClearChecked](../app/lib/features/lists/widgets/clear_checked.dart) counts the whole list and [ListActions](../app/lib/features/lists/state/list_actions.dart) submits a list-wide clear. Count and clear the same visible checked IDs. Recheck eligibility on submit and scope Undo to the actual change. Test a remote check between render and tap.
2. **Taking turns fairly.** [rotationOwner](../packages/den_core/lib/src/chores.dart) advances on calendar days or weeks. A job every other day with two kids switching daily lands on one child indefinitely. Show upcoming *due dates and owners* in the editor and flag a repeating pattern that skips someone. Preserve existing schedules. A future “Each time it's due” option should use scheduled occurrences, independent of skipped jobs, one-day handoffs and completion order.
3. **Sharing with Grandma.** [ListMenu](../app/lib/features/lists/widgets/list_menu.dart) sends text, [LinkedFamilyScreen](../app/lib/features/linked/linked_family_screen.dart) grants ongoing access, and inviting a member adds someone to this household. A parent wanting help with groceries should see the difference before choosing. Identify a receiving household by name. Do not imply a household grant goes to one person. Confirm from the receiving device and test revocation after reconnect.

## Short household trial

Recruit three households, including a pre-reader with a caregiver and two adults who shop separately. Use fictional family records. Start adults on Today and kids on their own board. Give the goal aloud without naming controls. Repeat one task after a simulated interruption. Use an iPhone at normal and enlarged text, an Android phone and a shared tablet. Compare the same tasks against the base build with order varied.

| Ask the participant | Proposed pass condition |
| --- | --- |
| “Who is driving to swim? Volunteer and then change your mind.” | Correct person and event, one tap to volunteer, Undo restores the original state. |
| “Give both kids their own bed job. Alternate dog duty every other day.” | Parent predicts the next four owners correctly. One child's completion leaves the other's bed job open. |
| “Find your next job. Show me what you do after step one.” | Child can proceed without an adult reading the screen. A repeat tap or offline replay never doubles credit. |
| “Finish Target while someone at home adds bread. Clear your purchases, then undo.” | No missed addition or change to Costco. Both phones agree after reconnect. |
| “Let Grandma's household see the picnic list, then stop sharing it.” | Parent predicts whether Grandma can edit. No other list appears. New changes stop arriving after revocation. |
| “Seat six people at two tables. Swap two cousins. Someone arrives late.” | No duplicate or lost guest. A parent can identify the free seat and a second viewer can find their place. |

Record unprompted completion, time, taps, wrong turns, requests for help and what the second device saw. Count field focus as a tap, exclude typing, and record scrolling separately to match [the earlier walkthrough](design/HOUSEMOM_PASS.md). Treat unintended disclosure, lost work or duplicate credit as release blockers. A repeated wrong turn in two households merits a redesign and retest. This sample is for finding friction, not estimating population success rates.
