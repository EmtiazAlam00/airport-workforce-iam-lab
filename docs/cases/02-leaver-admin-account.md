# Case 2: An offboarding that failed on an admin account

**Job duty:** terminations and troubleshooting
**Environment:** my Microsoft Entra ID lab. The airport and people are fictional. The failure was real and was not planned.

## Situation

Eight employees were leaving, and each had an approved leaver ticket. Seven closed on the first run. `LEAVE-006`, for Arjun Diallo, failed.

Arjun was a Systems Administrator, so he had two accounts: `arjun.diallo` for everyday work and `adm-arjun.diallo` for admin work. The admin account belonged to a group with the Helpdesk Administrator role.

## Risk

A former administrator's privileged account could have stayed active after he left. Someone with access to it could have reset passwords for some other users. Disabling only his everyday account would have looked like a finished offboarding while leaving the more powerful account open.

## Investigation

The closure log showed this error from Microsoft Graph:

```
403 Forbidden
Authorization_RequestDenied: Insufficient privileges to complete the operation.
```

- **What the error meant:** the request reached Entra ID, but the script was not allowed to make that change.
- **What was different:** Arjun was the only one of the eight leavers who owned an admin account.
- **Where it stopped:** the script disables the everyday account first, then the admin account. The failure most likely came at the admin account, before any groups were removed.
- **Cause:** Entra ID gives extra protection to accounts that hold admin roles, so an app that can edit ordinary users cannot automatically shut down administrators. The script had not requested the permission needed to disable one.
- **Why my own admin rights were not enough:** I was signed in as a Global Administrator, but a script acting for me can only use the permissions it has requested and been granted.

I used an AI assistant to help interpret the error, then made the change, ran the script again and checked the result in Entra ID.

My offline tests had passed because they use a simulated version of Graph that did not include this rule.

## Action

1. Added the `Directory.AccessAsUser.All` delegated permission to the leaver script, which lets it act with the signed-in administrator's rights.
2. Ran the script again. It skipped the seven closed tickets and processed only Arjun's.
3. Added the same permission to the two other scripts that disable or delete admin accounts.
4. Kept the failed entry in the log.

## Result

| Time (UTC, December 25) | Ticket | Result | Detail |
|---|---|---|---|
| 03:27:03 | `LEAVE-006` | Failed | 403, insufficient privileges |
| 03:31:20 | `LEAVE-006` | Closed | Both accounts disabled, access removed and verified |

![Closure log showing LEAVE-006 failed, then closed and verified](../screenshots/case2-log.png)

The ticket closed about four minutes after it failed. The script disabled both accounts, revoked their sessions and removed Arjun's four access groups. It then checked in Entra ID that both accounts were disabled and that his access groups were gone.

## Prevention

- **Failures stay visible.** The script closes a ticket only after checking the result, so this one was logged as failed instead of being missed.
- **Every admin account has an owner.** That link is how the script finds the second account when someone leaves.
- **Access reviews are a backstop.** My review looks for admin accounts with no owner.

**Limits of this lab:** `Directory.AccessAsUser.All` is a broad permission, because it lets the script do whatever the signed-in administrator can do. In a real company, I would look for a narrower option and limit who can run the script. I would also test offboarding with an admin account in a test tenant, and send an alert when a leaver ticket fails.
