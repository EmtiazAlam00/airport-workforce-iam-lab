"""Turn data/new-hires.csv into HR records and joiner tickets.

Python version of 10-Add-NewHires.ps1. It uses only the standard library and
does not touch Entra ID. Run 02-Invoke-Joiner.ps1 afterwards to create accounts.
Safe to re-run: a changed approval in new-hires.csv updates the ticket.

Usage:  python3 scripts/new_hires.py           save the changes
        python3 scripts/new_hires.py --check   check the request, save nothing
"""
import csv
import sys
from pathlib import Path

DATA = Path(__file__).resolve().parent.parent / "data"


def read(name):
    with open(DATA / f"{name}.csv", newline="", encoding="utf-8-sig") as f:
        return list(csv.DictReader(f))


def save(name, rows):
    with open(DATA / f"{name}.csv", "w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, rows[0].keys(), lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


def full_name(person):
    return f"{person['FirstName']} {person['LastName']}"


def problems(hire):
    """Things an analyst should question before any account is created."""
    found = []
    if hire["Status"] != "Approved":
        found.append(f"status is {hire['Status']}")
    elif not hire["Approver"] or not hire["ApprovedOn"]:
        found.append("approver or approval date missing")
    if hire["Approver"] and hire["Approver"] == hire["RequestedBy"]:
        found.append("requester approved their own request")
    if hire["EmploymentType"] == "Contractor" and not hire["ContractEndDate"]:
        found.append("contractor has no end date")
    return found


def main(check_only):
    department_of = {r["Role"]: r["Department"] for r in read("role-matrix")}
    rosters = {n: read(n) for n in ("hr-roster-day0", "hr-roster-current")}
    tickets = read("jml-tickets")

    for hire in read("new-hires"):
        emp_id, name = hire["EmployeeId"], full_name(hire)
        department = department_of.get(hire["Role"])
        if not department:
            sys.exit(f"{emp_id}: role '{hire['Role']}' is not in the role matrix")

        # The department manager is the active person there who reports to nobody.
        manager = next(p for p in rosters["hr-roster-current"]
                       if p["Department"] == department and not p["ManagerId"] and p["Status"] == "Active")

        for roster in rosters.values():
            same_id = next((p for p in roster if p["EmployeeId"] == emp_id), None)
            if same_id:
                if full_name(same_id) != name:
                    sys.exit(f"{emp_id} already belongs to {full_name(same_id)}")
                continue
            if any(full_name(p).lower() == name.lower() for p in roster):
                sys.exit(f"{name} already exists. The username would clash.")
            roster.append({
                "EmployeeId": emp_id, "FirstName": hire["FirstName"], "LastName": hire["LastName"],
                "Department": department, "Role": hire["Role"], "ManagerId": manager["EmployeeId"],
                "EmploymentType": hire["EmploymentType"], "StartDate": hire["StartDate"],
                "ContractEndDate": hire["ContractEndDate"], "Status": "Active",
            })

        joiners = [t for t in tickets if t["Type"] == "Joiner"]
        ticket = next((t for t in joiners if t["EmployeeId"] == emp_id), None)
        if not ticket:
            ticket = dict.fromkeys(tickets[0], "")
            ticket.update(TicketId=f"JOIN-{len(joiners) + 1:03}", Type="Joiner", EmployeeId=emp_id,
                          Name=name, EffectiveDate=hire["StartDate"], Reason="New hire")
            tickets.append(ticket)
        for field in ("RequestedBy", "Approver", "ApprovedOn", "Status"):
            ticket[field] = hire[field]

        issues = problems(hire)
        print(f"{ticket['TicketId']}  {name:<18} {hire['Role']:<26} {'HOLD: ' + '; '.join(issues) if issues else 'OK'}")

    if check_only:
        print("Check only. Nothing was saved.")
        return
    for name, rows in rosters.items():
        save(name, rows)
    save("jml-tickets", tickets)
    print("HR records and tickets saved. Next: ./scripts/02-Invoke-Joiner.ps1")


if __name__ == "__main__":
    main("--check" in sys.argv[1:])
