# Case 6: A manager who approved their own request

**Job duty:** access requests, approval checks and segregation of duties
**Environment:** my Microsoft Entra ID lab. The airport and people are fictional. I planted the self-approved ticket in the test data. The block, the group changes and the log entries are real.

## Situation

Kenji Costa, the Ground Handling Manager, asked to move Rosa Bouchard from Ramp Agent to Baggage Systems Technician (`MOVE-014`). The ticket was marked `Approved`, but the approver was also Kenji.

## Risk

The new role includes `SG-APP-BaggageControl-Operator`, which stands for operator access to baggage control. If one person can both request and approve access, nobody else checks whether it is needed. A mistake, or a deliberate misuse, would go straight through.

## Investigation

The mover script checks every ticket before it changes anything. It blocked this one and logged the reason: `Requester approved their own request`.

- **Was the status enough?** No. The status said `Approved`, so a check of that field alone would have let it through. The script also compares the requester with the approver.
- **Was Kenji the wrong approver?** He is Rosa's manager, so he would normally be a reasonable choice. The problem was that he had also made the request.
- **Who could approve it instead?** The HR data lists no manager above Kenji, so there was no obvious next person.
- **Did Rosa get any of the new access?** No. She still had only her four Ramp Agent groups.

![Rosa Bouchard's groups before the move: workforce, flight operations reader, ground handling and ramp agent. Object IDs covered](../screenshots/case6-rosa-groups-redacted.png)

## Action

1. Left `MOVE-014` blocked, as a record of what happened.
2. Opened a new ticket, `MOVE-015`, for the same move. The approver was Ibrahim Okafor, the Operations Manager, who works outside Kenji's department and did not make the request. I simulated this approval.
3. Updated Rosa's role in the HR data, so the next access review compares her with the right role.
4. Ran the mover script again. It removed her old access, added the new access, and read her groups back from Entra ID to confirm.

I used an AI assistant to prepare the new ticket and data changes, and ran the script in the tenant myself.

## Result

| Time (UTC) | Ticket | Approver | Result |
|---|---|---|---|
| December 25, 03:15 | `MOVE-014` | Kenji Costa | Blocked |
| December 28, 02:25 | `MOVE-015` | Ibrahim Okafor | Closed and verified |

| Group | Change |
|---|---|
| `SG-ALL-Workforce` | Kept |
| `SG-DEPT-GroundHandling` | Kept |
| `SG-ROLE-RampAgent` | Removed |
| `SG-APP-FlightOps-Reader` | Removed |
| `SG-ROLE-BaggageTechnician` | Added |
| `SG-APP-BaggageControl-Operator` | Added |

![Rosa Bouchard's groups after the move: workforce, baggage control, ground handling and baggage technician. Object IDs covered](../screenshots/case6-rosa-after-redacted.png)

## Prevention

- **Stop self-approval when the request is submitted,** not only when it is processed, so the requester finds out sooner.
- **Name an owner for each sensitive system.** The owner of baggage control should approve access to it. My data has no such role, so I chose another department's manager.
- **Name a backup approver** for managers who have nobody above them in the HR data.

**Limits of this lab:** I played every part, including the second approver. The script checks that the approver's name is different from the requester's. It does not check that the approver has the authority to approve, or that they really did. In a real company, the approver would sign in to a ticketing or access request system, which would record the approval.
