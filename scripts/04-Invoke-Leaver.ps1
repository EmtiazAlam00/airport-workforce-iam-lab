<# Offboards approved leavers: disable, revoke sessions, remove access, and do the same for any admin account they own. #>
$ErrorActionPreference = 'Stop'
Import-Module "$PSScriptRoot/../src/AirportIam.psm1" -Force
Connect-Lab 'Directory.AccessAsUser.All', 'User.ReadWrite.All', 'User.RevokeSessions.All', 'Group.ReadWrite.All', 'RoleManagement.ReadWrite.Directory'
$groups = Get-LabGroupMap
$byEmp = @{}; Get-LabUsers | Where-Object employeeId | ForEach-Object { $byEmp[$_.employeeId] = $_ }

$tickets = @(Get-OpenTickets 'Leaver'); $closed = 0
foreach ($t in $tickets) {
    $u = $byEmp[$t.EmployeeId]
    try {
        if (-not $u) { throw 'No account for this employee' }
        # Block sign-in first. Removing groups can wait a few seconds, sign-in cannot.
        Disable-LabUser $u.id
        $note = 'Disabled, sessions revoked'
        $owned = @(Get-LabAll "/users/$($u.id)/directReports?`$select=id,userPrincipalName" | Where-Object userPrincipalName -like 'adm-*')
        $ownedOk = $true
        foreach ($a in $owned) {
            Disable-LabUser $a.id
            Remove-LabMember $groups['SG-PRIV-IT-Admins'] $a.id
            $ownedOk = $ownedOk -and (Test-Disabled $a.id)
            $note += "; admin account $($a.userPrincipalName) also disabled"
        }
        $change = Set-UserAccess $u.id @() $groups
        $ok = (Test-UserAccess $u.id @()) -and (Test-Disabled $u.id) -and $ownedOk
        Write-Closure $t $u.userPrincipalName $change.Removed @() $ok $(if ($ok) { 'Closed' } else { 'Failed' }) $note
        if ($ok) { $closed++ }
    } catch {
        Write-Closure $t $u.userPrincipalName -Result Failed -Note "$_"
        Write-Warning "$($t.TicketId): $_"
    }
}
Write-Host "Leavers closed: $closed of $($tickets.Count)" -ForegroundColor Green
