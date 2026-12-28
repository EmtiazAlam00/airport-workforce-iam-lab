# Airport Workforce IAM Lab

**Status:** complete (December 2026).

Identity lifecycle for a fictional airport in Microsoft Entra ID: 100 employees, 6 departments, 20 roles. It covers joiner, mover and leaver provisioning through Microsoft Graph, role-based groups, passkeys, Conditional Access and an access review.

All people, tickets and the airport are invented. It runs in a personal lab tenant. The access problems found in the review were planted on purpose, which is explained below.

## Why an airport

A screening officer who moves to the badge office should lose screening access the same day. Airports have shift work, many contractors and a few roles where wrong access is a safety problem, so they make a good test of identity lifecycle controls.

## How it works

```mermaid
flowchart LR
  HR[HR roster CSV] --> T[Ticket]
  T --> A{Approved by someone<br/>other than the requester?}
  A -- No --> B[Blocked and logged]
  A -- Yes --> G[Microsoft Graph]
  M[Role matrix CSV] --> G
  G --> E[Entra ID]
  E --> V[Read back and compare]
  V --> L[Closure log]
  E --> R[Access review vs HR and role matrix]
  R --> F[Findings: issue, risk, recommendation]
```

| Event | What the script does |
|---|---|
| Joiner | Creates the account, adds role groups, sets the manager. IT admins also get a separate admin account with a named owner |
| Mover | Removes old access first, then adds new access and updates title, department and manager |
| Leaver | Disables sign-in first, revokes sessions, removes groups, and disables any admin account the person owned |

Every change is read back from Entra ID before the ticket closes.

## Conditional Access

| Policy | Applies to | Rule |
|---|---|---|
| CA01 | All users | MFA required |
| CA02 | Security screening | Passkey required, sign in again after 8 hours |
| CA03 | IT admin accounts | Passkey required, sign in again after 1 hour |
| CA04 | All users | Legacy authentication blocked |
| CA05 | Security screening, IT admins | Blocked outside Canada |

A break-glass account is excluded from all five. Policies start in report-only mode, and the script refuses to run if the break-glass group is empty.

## Results

| Measure | Expected | My run |
|---|---|---|
| Joiner tickets closed | 100 | 100 |
| Mover tickets closed | 12 of 14 | 12 of 14 |
| Tickets blocked at approval | 2 (one pending, one self-approved) | 2 |
| Leaver tickets closed | 8 | 8 (one needed a retry) |
| Findings: access that does not match role | 4 | 4 |
| Findings: expired contractors | 3 | 3 |
| Findings: unowned admin accounts | 2 | 2 |
| Findings after remediation | 0 | 0 |

The leaver retry, and what caused it, is explained in the [progress log](docs/PROGRESS.md).

The table covers the original run on December 24 and 25. On December 26, I added five more joiners. Four closed on the first run, and one was blocked until its approval was recorded. On December 28 (UTC), I closed one more mover: a new ticket with an independent approval, replacing the self-approved one.

## Case studies

- [Five new hires, one not approved](docs/cases/01-new-hire-approval.md): provisioning and approval checks
- [An offboarding that failed on an admin account](docs/cases/02-leaver-admin-account.md): terminations and troubleshooting
- [A role change with old access left behind](docs/cases/03-mover-kept-old-access.md): role changes, access reviews and least privilege (planted problem)
- [Contractors with active accounts after their contracts ended](docs/cases/04-expired-contractors.md): access reviews, contractor offboarding and a process fix
- [A new hire who needs a passkey before she has one](docs/cases/05-first-passkey.md): MFA, Conditional Access and first-day onboarding
- [A manager who approved their own request](docs/cases/06-self-approved-request.md): access requests and segregation of duties (planted problem)

Evidence: [`evidence/IAM-Lab-Evidence.xlsx`](evidence/IAM-Lab-Evidence.xlsx) and `evidence/public/`. The tenant domain is replaced with `airportlab.example` in published files.

## What is simulated

- Employees, tickets and approvals are generated data. There is no HR system or ticketing tool.
- `07-Add-ReviewExceptions.ps1` plants the stale access and unowned admin accounts. The expired contractors come from end dates in the HR data. The review script does not read the planted list. It finds problems by comparing live Entra ID data with HR and the role matrix.
- Passkeys were registered for two pilot users and one new hire, not 100 people.
- App groups such as `SG-APP-BaggageControl-Operator` stand for applications and are not connected to real ones.

## Run it

Test the logic without a tenant (PowerShell 7):

```
pwsh ./tests/Test-Offline.ps1
```

For a real tenant, follow [`docs/RUN-GUIDE.md`](docs/RUN-GUIDE.md).

## What I would do next

- Replace the CSV feed with HR-driven provisioning and Lifecycle Workflows
- Make admin rights time-limited with Privileged Identity Management
- Run the scripts under an app registration with a certificate and only the permissions each one needs
