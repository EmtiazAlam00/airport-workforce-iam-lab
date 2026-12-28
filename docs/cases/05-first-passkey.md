# Case 5: A new hire who needs a passkey before she has one

**Job duty:** MFA, Conditional Access and first-day onboarding
**Environment:** my Microsoft Entra ID lab. The airport and people are fictional. The policy, sign-ins and passkey are real.

## Situation

Nadine Bergeron was hired as a Screening Officer (`JOIN-101`). Conditional Access policy CA02 requires security screening staff to sign in with a phishing-resistant method, which in this lab means a passkey. On her first day, she did not have one yet.

This looked like a dead end: she needed a passkey to sign in, and needed to sign in to create a passkey.

## Risk

The easy fix would be to exclude her from CA02 or turn the policy off until she was set up. Either one would leave a screening account without its strongest protection, and exceptions like that are easy to forget.

I wanted to know whether the policy could stay on for everyone, including her.

## Investigation

I tested it before changing anything. As an administrator, I gave Nadine a Temporary Access Pass, a code that works for one hour, and used it to sign in as her. CA02 stayed on. It does not accept a temporary pass as a phishing-resistant method.

I checked two things:

1. Can she register a passkey with only the temporary pass?
2. Can the temporary pass open anything else?

## Action

1. Issued the temporary pass.
2. Registered a passkey for her account.
3. Tried to open My Apps with a temporary pass instead of the passkey.
4. Compared the results with the Entra ID audit and sign-in logs.

## Result

| Time (UTC, December 27) | Event | Source |
|---|---|---|
| 16:52 | Temporary Access Pass issued | Audit log |
| 16:55 | Passkey registration started | Audit log |
| 16:56 | Passkey registered | Audit log |
| 16:57 to 17:24 | Nine sign-ins recorded, all with CA02 result `success` | Sign-in log |
| About 17:24 | Temporary pass not enough on its own: Entra ID asked for a passkey | Screenshot |

**Yes, she could register a passkey.** She went from a temporary pass to a passkey in about four minutes, with no exception to the policy.

![Audit log for Nadine: temporary pass issued at 16:52 and passkey registered at 16:56 UTC](../screenshots/case5-audit-log-redacted.png)

The later rows are from repeat testing. I issued two more passes, at 17:09 and 17:28, and started registration twice more without completing it.

![Nadine's Security info page, listing a synced passkey and a temporary access pass. Username covered](../screenshots/case5-passkey-registered-redacted.png)

**No, the temporary pass did not open My Apps.** Entra ID asked for a stronger method.

![Entra ID asking for face, fingerprint, PIN or security key after a temporary pass was used. Username covered](../screenshots/case5-passkey-required-redacted.png)

The completed sign-ins in the log all met CA02:

![Sign-in log for Nadine: nine sign-ins to My Signins and My Profile, all with CA02 result success](../screenshots/case5-sign-in-log-redacted.png)

I had expected to need a separate onboarding group with its own rule. The test showed that this tenant did not need one, so I did not add it.

## Prevention

- **Check who the person is before giving them a temporary pass.** Whoever holds it can register their own passkey on the account. In a real company, I would do this in person or on a video call with their manager.
- **Keep the pass short and make it single use.** My script allows it to be used more than once within the hour, which I would change.
- **Limit where security details can be registered,** such as only from the airport network.
- **Alert on every temporary pass issued,** so an unexpected one is noticed.

**Limits of this lab:** I played both the administrator and the new hire, on one computer. I tested one person in one tenant, and other policy settings could block registration. The audit log confirms when the passkey was registered, but I did not capture a sign-in log entry for the registration itself. The refused attempt is shown only by the screenshot, not by a log entry, and its time comes from the screenshot file. The passkey was a synced one, stored in Google Password Manager. A company might require passkeys tied to one device for this role.
