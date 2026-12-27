# Case 1: Five new hires, one not approved

**Job duty:** user provisioning and approval checks
**Environment:** my Microsoft Entra ID lab. The airport, people and approvals are fictional, and I played both HR and the approving manager.

## Situation

HR sent five new hires starting Monday, December 28, 2026. Four were approved. The fifth, Hana Kwon, a Service Desk Analyst, was still waiting for her manager's approval.

## Risk

Creating Hana's account early would give her access that nobody had authorized. Service desk staff help other people with their accounts, so that access needs a clear owner and a record of who approved it.

## Investigation

I ran the joiner script for all five tickets. It closed four and blocked `JOIN-105` with the reason `Status is Pending`. The ticket had no approver and no approval date, so the block was correct.

![Script output: JOIN-105 blocked because its status is Pending, and 4 of 4 approved joiners closed](../screenshots/case1-blocked.png)

After I recorded the approval, the ticket still showed as on hold. I had edited a copy of the request file in another folder, not the one the script reads.

## Action

1. Left the ticket blocked until there was an approval to record.
2. Recorded the approval from Hana's manager, Amelie Gagnon, in the correct request file.
3. Updated the ticket and ran the joiner script again. It skipped the four closed tickets and processed only Hana's.
4. Kept the blocked entry in the log.

## Result

| Time (UTC, December 26) | Ticket | Result | Detail |
|---|---|---|---|
| 21:58:13 | `JOIN-105` | Blocked | Status is Pending |
| 22:21:56 | `JOIN-105` | Closed | Approved by Amelie Gagnon, access verified |

![Script output from the second run: 1 of 1 joiners closed](../screenshots/case1-closed.png)

![Closure log showing JOIN-105 blocked, then closed](../screenshots/case1-log.png)

All five tickets closed. Hana received the four groups defined for her role. The script read her groups back from Entra ID and compared them with the role matrix before closing the ticket.

![Hana Kwon's four groups in Entra ID, with object IDs covered](../screenshots/case1-groups.png)

## Prevention

The script blocks a ticket if it is not approved, has no approver or date, was approved by the person who requested it, or was approved after the start date.

**Limits of this lab:** approvals are text in a CSV file, so anyone who can edit the file could enter one. In a real company, I would want approvals to come from a ticketing or identity governance tool that records who approved and when. The script also creates accounts as soon as they are approved, so I would add a check to keep them disabled until the start date.
