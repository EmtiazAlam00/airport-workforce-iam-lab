<#
Plays the part of HR: turns data/new-hires.csv into HR records and joiner tickets.
It does not touch Entra ID. Run 02-Invoke-Joiner.ps1 afterwards to create the accounts.
Safe to re-run. If a hire's approval changes in new-hires.csv, the ticket is updated.
#>
$ErrorActionPreference = 'Stop'
$data = Join-Path $PSScriptRoot '../data'
function Read-Data($n) { @(Import-Csv "$data/$n.csv") }
function Save-Data($n, $rows) { $rows | Export-Csv "$data/$n.csv" -UseQuotes AsNeeded -Encoding utf8 }

$dept = @{}; Read-Data 'role-matrix' | ForEach-Object { $dept[$_.Role] = $_.Department }
$rosters = @{ 'hr-roster-day0' = Read-Data 'hr-roster-day0'; 'hr-roster-current' = Read-Data 'hr-roster-current' }
$tickets = Read-Data 'jml-tickets'

foreach ($h in Read-Data 'new-hires') {
    $d = $dept[$h.Role]
    if (-not $d) { throw "$($h.EmployeeId): role '$($h.Role)' is not in the role matrix" }
    # The department manager is the active person there who reports to nobody.
    $mgr = $rosters['hr-roster-current'] | Where-Object { $_.Department -eq $d -and -not $_.ManagerId -and $_.Status -eq 'Active' } | Select-Object -First 1

    foreach ($r in @($rosters.Keys)) {
        $same = $rosters[$r] | Where-Object EmployeeId -eq $h.EmployeeId
        if ($same) {
            if ("$($same.FirstName) $($same.LastName)" -ne "$($h.FirstName) $($h.LastName)") { throw "$($h.EmployeeId) already belongs to $($same.FirstName) $($same.LastName)" }
            continue
        }
        if ($rosters[$r] | Where-Object { $_.FirstName -eq $h.FirstName -and $_.LastName -eq $h.LastName }) { throw "$($h.FirstName) $($h.LastName) already exists. The username would clash." }
        $rosters[$r] += [pscustomobject][ordered]@{
            EmployeeId = $h.EmployeeId; FirstName = $h.FirstName; LastName = $h.LastName; Department = $d; Role = $h.Role
            ManagerId = $mgr.EmployeeId; EmploymentType = $h.EmploymentType; StartDate = $h.StartDate
            ContractEndDate = $h.ContractEndDate; Status = 'Active'
        }
    }

    $t = $tickets | Where-Object { $_.Type -eq 'Joiner' -and $_.EmployeeId -eq $h.EmployeeId }
    if (-not $t) {
        $t = [pscustomobject][ordered]@{
            TicketId = 'JOIN-{0:000}' -f (@($tickets | Where-Object Type -eq 'Joiner').Count + 1); Type = 'Joiner'
            EmployeeId = $h.EmployeeId; Name = "$($h.FirstName) $($h.LastName)"; NewDepartment = ''; NewRole = ''; NewManagerId = ''
            RequestedBy = ''; Approver = ''; ApprovedOn = ''; EffectiveDate = $h.StartDate; Status = ''; Reason = 'New hire'
        }
        $tickets += $t
    }
    $t.RequestedBy = $h.RequestedBy; $t.Approver = $h.Approver; $t.ApprovedOn = $h.ApprovedOn; $t.Status = $h.Status
    Write-Host ("{0}  {1,-18} {2,-26} {3}" -f $t.TicketId, $t.Name, $h.Role, $t.Status)
}
foreach ($r in $rosters.Keys) { Save-Data $r $rosters[$r] }
Save-Data 'jml-tickets' $tickets
Write-Host 'HR records and tickets saved. Next: ./scripts/02-Invoke-Joiner.ps1' -ForegroundColor Green
