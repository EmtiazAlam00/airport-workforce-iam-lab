# Case 3: A role change with old access left behind

**Job duty:** role changes, access reviews and least privilege
**Environment:** my Microsoft Entra ID lab. The airport and people are fictional. I planted this access problem on purpose to test the review.

## Situation

Farid Murphy moved from Screening Officer to Badge Office Clerk. His role change ticket, `MOVE-002`, closed correctly: his three screening groups were removed and the three groups for his new role were added.

I then gave him back one screening group, `SG-APP-ScreeningOps-User`. In the scenario, he got it back to help with a handover, and nobody removed it afterwards.

## Risk

Farid had access from two jobs at once. A Badge Office Clerk can issue badges, and his old group stood for access to the screening system. One person should not hold both without a reason, because a mistake, misuse or a stolen account would affect two security areas instead of one.

His job title was already correct in Entra ID, so checking his profile alone would not have shown the problem.

## Investigation

I ran an access review across 107 accounts. It compared each person's groups with the role matrix for their current job in the HR records. It did not read the list of planted problems.

| Review item | Detail |
|---|---|
| Finding | `AR-005`, access does not match role |
| Severity | Medium |
| Current role | Badge Office Clerk |
| Extra access | `SG-APP-ScreeningOps-User` |

![Access review finding AR-005 with the decision Remove](../screenshots/case3-finding.png)

The closure log showed that the mover process had removed this group on December 25. The access had been added again later, so the role change itself had not failed.

## Action

1. Chose `Remove` for this group. I did not disable the account, because Farid is a current employee who needs his badge office access.
2. Ran the remediation script, which removed only the screening group.
3. Ran the access review again to check the result.

My first remediation pass did not include a decision for Farid, so his extra access stayed in place. The follow-up review still showed open findings. I completed the missing decisions and ran the remediation again.

## Result

| Time (UTC) | Event |
|---|---|
| December 25, 03:15 | Role change closed, screening access removed |
| Later | Screening group added back (planted) |
| December 26, 01:31 | Screening group removed after the review |

The final review found no problems on any account. Farid kept the four groups for his current role and nothing else.

![Farid Murphy's four groups in Entra ID after the fix, with object IDs covered](../screenshots/case3-farid-groups-redacted.png)

## Prevention

- **Give temporary access an end date.** Handover access should expire by itself instead of relying on someone to remember it.
- **Require a ticket for access outside a person's role,** with an approver and a reason.
- **Review access after role changes,** as well as on a regular schedule.
- **Flag risky combinations,** such as screening and badge office access held by the same person.

**Limits of this lab:** the application groups are not connected to real systems, and I made the review decisions myself. In a real company, Farid's manager or the owner of the screening system should confirm whether he still needs the access.
