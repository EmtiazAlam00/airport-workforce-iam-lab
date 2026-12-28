# Progress log

## December 25, 2026: passkeys, Conditional Access and access review

### Summary

I registered passkeys for two pilot users, tested five Conditional Access policies in report-only mode and then enforced them. I ran an access review across 107 accounts, fixed all 9 findings, and confirmed with a second review that none were left.

### Results

| Step | Result |
|---|---|
| Passkeys registered | 2 pilot users: a screening officer and an IT admin account |
| Conditional Access policies | 5 enforced, with the break-glass account excluded |
| Accounts reviewed | 107 |
| Findings in the first review | 9 |
| Findings after remediation | 0 |

### Passkeys and Conditional Access

- Pilots signed in with a one-hour Temporary Access Pass to register a passkey, then used only the passkey.
- Policies ran in report-only mode first, so I could check their effect in the sign-in logs before anyone was blocked.
- Security defaults were turned off just before enforcement, because the Conditional Access policies replace them.

### Access review

| Finding | Count | Action |
|---|---|---|
| Access does not match current role | 4 | Removed the old group. These are current employees, so their accounts stayed active |
| Expired contractor still enabled | 3 | Disabled the account, revoked sessions and removed groups |
| Admin account with no owner | 2 | Disabled the account and removed its privileged access |

The stale access and unowned admin accounts were planted for this exercise. The review script finds them by comparing live Entra ID data with HR records and the role matrix, and does not read the planted list.

**What I learned:** the first remediation pass was incomplete, and the follow-up review still showed 8 findings. I corrected the decisions that did not fit, ran it again and got to 0. Without the second review, I would not have known the work was unfinished.

### Next steps

1. Write up each finding as issue, risk and recommendation.
2. Publish the evidence workbook and redacted screenshots.
3. Remove the lab from the tenant before the P2 trial ends.


## December 24, 2026: tenant setup and identity lifecycle

### Summary

I set up a Microsoft Entra ID lab tenant and provisioned 100 fictional airport employees through Microsoft Graph with PowerShell. I then ran the mover and leaver processes. One leaver ticket failed because the person owned a privileged account. I traced it to a missing permission and updated the script.

### Results

| Step | Result |
|---|---|
| Offline tests | All checks passed |
| Groups created | 39 |
| Joiner tickets | 100 of 100 closed |
| Mover tickets | 12 of 14 closed, 2 blocked at approval as designed |
| Leaver tickets, first run | 7 of 8 closed |
| Leaver tickets, after the fix | 8 of 8 closed |

### What I did

**Tenant and admin accounts**
- Created two cloud-only Global Administrators with MFA: one for running the lab and one break-glass account for emergencies.
- Activated a Microsoft Entra ID P2 trial, which Conditional Access and role-assignable groups need.

**Role-based groups**
- Created the groups from a role matrix covering 6 departments and 20 job roles.
- 37 are access groups: 1 for all staff, 6 department, 20 role and 10 application.
- The other 2 are a privileged IT admin group holding the Helpdesk Administrator role, and a group that will exclude the break-glass account from Conditional Access.

**Joiners**
- Created an account for each approved ticket, added its role groups and set its manager.
- Gave systems administrators and IAM analysts a separate admin account with a named owner.
- Read each account's groups back from Entra ID before closing its ticket.

**Movers and leavers**
- The mover script removes old access before adding new access. It blocked two of the 14 tickets: one still pending, and one approved by its own requester.
- The leaver script disables sign-in, revokes sessions and removes groups. It also disables any admin account the person owned.

### Issue: a leaver who owned an admin account

| | |
|---|---|
| **What happened** | Ticket `LEAVE-006` failed with `403 Authorization_RequestDenied`. The other 7 leavers closed normally. |
| **Cause** | The leaver was a systems administrator with a separate privileged account. Entra ID protects accounts that hold admin roles, and the script had not requested the extra permission. |
| **Why testing missed it** | The offline tests use a simulated Graph, which did not reproduce this rule. |
| **Risk** | A former administrator's privileged account could stay active after they leave. |
| **Fix** | Added the `Directory.AccessAsUser.All` delegated permission to the scripts that disable or delete admin accounts. |
| **What worked** | The script logged the ticket as failed instead of closing it, so the gap was visible. |

### Next steps (completed December 25)

1. Enable passkeys and register them for two pilot users.
2. Deploy five Conditional Access policies in report-only mode, test them, then enforce them.
3. Run the access review, fix what it finds, and write up each finding as issue, risk and recommendation.

All employees, tickets and the airport are fictional.
