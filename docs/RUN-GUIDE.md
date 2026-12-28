# Run guide

Works on a Mac. Nothing runs in a virtual machine.

**Save the P2 trial for last.** It lasts 30 days, so do steps 0 to 2 first and start the trial in step 3 when you are ready to work.

## 0. Test offline

1. Install PowerShell 7 from the Arm64 `.pkg` on [Microsoft's page](https://learn.microsoft.com/en-us/powershell/scripting/install/install-powershell-on-macos).
2. In Terminal, go to the project folder and run:

```
pwsh ./tests/Test-Offline.ps1
```

You should see `All checks passed`. This uses a fake Graph, so **it is not evidence for your resume**.

## 1. Get a tenant

Use a tenant that holds nothing else. Signing up for an Azure free account creates one. Free and trial tenants cannot create a second tenant from the admin center, so a separate sign-up is the usual route. **Never use a work or school tenant.**

If you reuse the tenant behind your existing Azure account, these policies will apply to your own sign-in there too.

## 2. Create two admin accounts by hand

At [entra.microsoft.com](https://entra.microsoft.com), create both as cloud users with the Global Administrator role:

| Account | Use |
|---|---|
| `labadmin@yourtenant.onmicrosoft.com` | Runs the scripts |
| `breakglass01@yourtenant.onmicrosoft.com` | Emergency only, excluded from every policy |

Sign in to each once and register MFA. Admin portals require MFA even for break-glass accounts. Keep the break-glass password in your password manager.

## 3. Turn on the P2 trial and connect

1. Signed in as `labadmin`, start the Microsoft Entra ID P2 trial from the Licenses area. Check that it shows as active. Conditional Access needs it.
2. Turn off auto-renewal if the trial offers it.
3. Copy `config.example.json` to `config.json` and fill in the three values. Git ignores this file.
4. In `pwsh`:

```powershell
Install-Module Microsoft.Graph.Authentication -Scope CurrentUser
./scripts/01-Initialize-Tenant.ps1
```

Sign in as `labadmin` when the browser opens, and accept the permissions after reading them.

**Screenshot:** the groups list.

## 4. Joiners, movers, leavers

```powershell
./scripts/02-Invoke-Joiner.ps1
./scripts/03-Invoke-Mover.ps1
./scripts/04-Invoke-Leaver.ps1
```

Expect 102, 13 and 8 closed. Three joiner tickets (`JOIN-050`, `JOIN-056` and `JOIN-070`) are **meant** to be blocked because the contracts have ended, and two mover tickets because of their approvals. My original run closed 100 of 100 joiners, before the contract check and the five later hires were added. If any fail, run the same script again. It picks up only what is not closed.

Before running 03, open one mover in Entra (Farid Murphy, `E1030`) and screenshot his groups. Screenshot them again afterwards.

**Screenshots:** the before and after above, a disabled leaver, and the audit log entries for one ticket.

## 5. Passkeys

Pick two pilots: one active screening officer and one `adm-` account. In Entra, filter users by department to find them. Then:

```powershell
./scripts/05-Enable-Passkeys.ps1 -PilotUpn first@yourtenant.onmicrosoft.com, adm-second@yourtenant.onmicrosoft.com
```

1. In Entra, open Authentication methods > Passkey (FIDO2) and check the default profile. To save passkeys in iCloud Keychain, it must allow **synced** passkeys and not enforce attestation.
2. In a private window, sign in as each pilot with the pass shown and add a passkey.

Do this **before** step 7. Once CA02 and CA03 are on, a pilot without a passkey is locked out.

**Screenshot:** the registered passkey on the user's Authentication methods page. Never screenshot a Temporary Access Pass.

## 6. Conditional Access in report-only

```powershell
./scripts/06-Deploy-ConditionalAccess.ps1
```

Sign in as a pilot, then open that sign-in in the sign-in logs and read its Report-only tab. If Entra refuses the policies because of security defaults, do point 1 of step 7 first.

## 7. Enforce and test

1. In Entra, go to Overview > Properties > Manage security defaults and turn them **off**. Conditional Access replaces them.
2. Straight away, run:

```powershell
./scripts/06-Deploy-ConditionalAccess.ps1 -Enforce
```

3. Run these tests and record each result:

| Test | Expected |
|---|---|
| Screening pilot signs in with a passkey | Allowed |
| Screening pilot signs in with a Temporary Access Pass | Refused, asks for a passkey |
| Admin pilot signs in with a passkey | Allowed, asked again after 1 hour |
| What If tool: screening pilot from another country | CA05 blocks |
| Break-glass account signs in | Works, no lab policy applied |

If you lock yourself out, sign in as `breakglass01` and set the policy to Off.

## 8. Access review

```powershell
./scripts/07-Add-ReviewExceptions.ps1
./scripts/08-Invoke-AccessReview.ps1
```

Expect 6 findings: 4 for access that does not match the role and 2 for unowned admin accounts. My original run had 9, because three expired contractors already had accounts. Open `evidence/access-review.csv` and decide on each one: `Remove`, `Disable` or `Accept`. Add your name as Reviewer. Save as CSV, then:

```powershell
./scripts/09-Resolve-Findings.ps1
./scripts/08-Invoke-AccessReview.ps1 -OutFile access-review-after.csv
```

The second review should find 0.

## 9. Write it up

1. Paste both CSV files into `evidence/IAM-Lab-Evidence.xlsx` as its first sheet explains.
2. Write F-01 to F-09 **in your own words**. Interviewers will ask about these. For each: what is wrong, what someone could do with it, how to fix it now, and how to stop it happening again.
3. Fill in the Results table in `README.md` with your numbers, even where they differ from the expected ones.

## 10. Publish

Check first that nothing private is included: no `config.json`, no passes, and no tenant ID or personal email in screenshots. The CSV logs contain your tenant's domain name, which is low risk but is your choice.

```
git init && git add . && git status
git commit -m "Airport Workforce IAM Lab"
```

Create an empty GitHub repository and push to it.

## 11. Clean up

After you have your evidence, and before the trial ends:

```powershell
./scripts/99-Remove-Lab.ps1
```

Turn security defaults back on.

## Be ready to answer

- Why is old access removed before new access is added?
- Why disable sign-in before removing groups?
- What stops someone from approving their own request?
- Why does the script read the result back instead of trusting the API response?
- Why is break-glass excluded, and how would you monitor it?
- What makes a passkey resistant to phishing when a texted code is not?
- Why do admins have a second account, and who owns it?
- Your findings were planted. How would the review work on real data?
