# Case 4: Contractors with active accounts after their contracts ended

**Job duty:** access reviews and contractor offboarding
**Environment:** my Microsoft Entra ID lab. The airport and people are fictional. The expired end dates were part of the generated HR data, so this problem was expected.

## Situation

An access review of 107 accounts found three contractors whose contracts had ended but whose accounts were still enabled.

| Review item | Contractor | Role | Contract ended | Days past the end date at review |
|---|---|---|---|---|
| `AR-003` | Anika Haddad | Ramp Agent | October 30, 2026 | 56 |
| `AR-006` | Jin Pelletier | Baggage Systems Technician | November 30, 2026 | 25 |
| `AR-009` | Yusuf Morales | Screening Officer | December 11, 2026 | 14 |

## Risk

A contractor whose work has ended no longer has a reason to sign in. If the account stays enabled, that person, or anyone who gets their password, could still use it. These accounts belonged to groups for flight operations, baggage control and security screening, so I treated all three as high severity.

## Investigation

The review compared the contract end dates in the HR records with the live accounts in Entra ID.

![Access review findings for the three expired contractors](../screenshots/case4-findings.png)

- **Why nobody had offboarded them:** HR still listed all three as `Active`, and none had a leaver ticket. The leaver process works from tickets, so it had nothing to act on.
- **A second gap, in my own process:** the contracts had already ended when the joiner script created these accounts on December 25. At the time, the script checked for approval but not for an expired contract. It should have stopped these three tickets.

## Action

1. Chose `Disable` for all three, because the whole account was no longer needed, not just one group.
2. Ran the remediation script. For each account, it blocked sign-in, revoked active sessions and removed the access groups.
3. Ran the review again. My first pass had included only Anika, so I added the missing decisions and repeated the remediation.

I disabled the accounts instead of deleting them, so they can still be checked or restored if a contract is extended.

**Fixing the gap:** I then used an AI assistant to add a contract check to the joiner process. It blocks a contractor whose contract has ended or who has no end date, and logs the reason. New offline tests failed before the change and passed after it.

## Result

| Time (UTC, December 26) | Event |
|---|---|
| 01:11 | Anika's account disabled |
| 01:31 | Jin's and Yusuf's accounts disabled |

The final review found no expired contractors with an enabled account, and no other findings.

![Yusuf Morales's account in Entra ID: disabled, with no group memberships. Domain and object ID covered](../screenshots/case4-yusuf-disabled-redacted.png)

In the offline tests, the new check blocks the same three tickets (`JOIN-050`, `JOIN-056` and `JOIN-070`) and creates no accounts for them. These tests use a simulated Graph. I have not run the new check on an expired contractor in the live tenant, and the original log rows are unchanged.

## Prevention

- **Check the end date before creating an account.** The joiner process now does this.
- **Set an expiry when the account is created,** so access ends on the contract date without waiting for a ticket.
- **Warn the manager before the end date,** so they can extend the contract or confirm that the person is leaving.
- **Keep the access review as a backstop** for anything the first three miss.

**Limits of this lab:** the review runs only when I start it, and I made the decisions myself. The joiner check only stops new accounts, so it does not disable one when a contract ends later. In a real company, the contractor's manager should confirm the end date, and the check should run automatically.
