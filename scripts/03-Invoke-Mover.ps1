<# Processes approved role changes: remove old access, add new access, update HR attributes, verify, close. #>
$ErrorActionPreference = 'Stop'
Import-Module "$PSScriptRoot/../src/AirportIam.psm1" -Force
Connect-Lab 'User.ReadWrite.All', 'Group.ReadWrite.All'
$groups = Get-LabGroupMap; $roles = Get-RoleMap
$byEmp = @{}; Get-LabUsers | Where-Object employeeId | ForEach-Object { $byEmp[$_.employeeId] = $_ }

$tickets = @(Get-OpenTickets 'Mover'); $closed = 0
foreach ($t in $tickets) {
    $u = $byEmp[$t.EmployeeId]
    try {
        if (-not $u) { throw 'No account for this employee' }
        $want = $roles[$t.NewRole].Groups
        $change = Set-UserAccess $u.id $want $groups
        Invoke-Lab PATCH "/users/$($u.id)" @{ department = $t.NewDepartment; jobTitle = $t.NewRole } | Out-Null
        Set-Manager $u.id $byEmp[$t.NewManagerId].id
        $ok = Test-UserAccess $u.id $want
        Write-Closure $t $u.userPrincipalName $change.Removed $change.Added $ok $(if ($ok) { 'Closed' } else { 'Failed' }) "$($u.jobTitle) -> $($t.NewRole)"
        if ($ok) { $closed++ }
    } catch {
        Write-Closure $t $u.userPrincipalName -Result Failed -Note "$_"
        Write-Warning "$($t.TicketId): $_"
    }
}
Write-Host "Movers closed: $closed of $($tickets.Count)" -ForegroundColor Green
