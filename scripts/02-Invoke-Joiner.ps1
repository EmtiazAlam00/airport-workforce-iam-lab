<# Provisions every approved joiner ticket: account, role groups, manager, then a read-back check. Safe to re-run. #>
$ErrorActionPreference = 'Stop'
Import-Module "$PSScriptRoot/../src/AirportIam.psm1" -Force
Connect-Lab 'User.ReadWrite.All', 'Group.ReadWrite.All', 'RoleManagement.ReadWrite.Directory'
$cfg = Get-LabConfig; $groups = Get-LabGroupMap; $roles = Get-RoleMap; $tag = Get-LabTag
$hr = @{}; Get-LabData 'hr-roster-day0' | ForEach-Object { $hr[$_.EmployeeId] = $_ }
$byUpn = @{}; Get-LabUsers | ForEach-Object { $byUpn[$_.userPrincipalName] = $_.id }

function Get-Upn($p, $prefix = '') { "$prefix$($p.FirstName).$($p.LastName)@$($cfg.Domain)".ToLower() }
function New-Account($upn, $display, $extra) {
    if ($byUpn[$upn]) { return $byUpn[$upn] }
    $body = @{
        accountEnabled = $true; displayName = $display; userPrincipalName = $upn; mailNickname = ($upn -split '@')[0]
        companyName = $tag; usageLocation = 'CA'
        passwordProfile = @{ forceChangePasswordNextSignIn = $true; password = New-LabPassword }
    } + $extra
    $byUpn[$upn] = (Invoke-Lab POST '/users' $body).id
    $byUpn[$upn]
}

# Pass 1: accounts. Managers must exist before anyone can report to them.
$tickets = @(Get-OpenTickets 'Joiner')
foreach ($t in $tickets) {
    $p = $hr[$t.EmployeeId]
    New-Account (Get-Upn $p) "$($p.FirstName) $($p.LastName)" @{
        givenName = $p.FirstName; surname = $p.LastName; department = $p.Department; jobTitle = $p.Role
        employeeId = $p.EmployeeId; employeeType = $p.EmploymentType
    } | Out-Null
}
Write-Host "$($tickets.Count) accounts in place. Assigning access..."

# Pass 2: access, manager, verification, closure.
$closed = 0
foreach ($t in $tickets) {
    $p = $hr[$t.EmployeeId]; $upn = Get-Upn $p; $id = $byUpn[$upn]
    try {
        $want = $roles[$p.Role].Groups
        $change = Set-UserAccess $id $want $groups
        if ($p.ManagerId) { Set-Manager $id $byUpn[(Get-Upn $hr[$p.ManagerId])] }
        $note = ''
        if ($roles[$p.Role].HasAdmin) {
            # Admin work happens on a separate account. Its "manager" is the person who owns it.
            $admUpn = Get-Upn $p 'adm-'
            $adm = New-Account $admUpn "ADM $($p.FirstName) $($p.LastName)" @{ department = $p.Department; jobTitle = 'Admin account' }
            Set-Manager $adm $id
            Add-LabMember $groups['SG-PRIV-IT-Admins'] $adm
            $note = "Admin account $admUpn created"
        }
        $ok = Test-UserAccess $id $want
        Write-Closure $t $upn $change.Removed $change.Added $ok $(if ($ok) { 'Closed' } else { 'Failed' }) $note
        if ($ok) { $closed++ }
    } catch {
        Write-Closure $t $upn -Result Failed -Note "$_"
        Write-Warning "$($t.TicketId): $_"
    }
}
Write-Host "Joiners closed: $closed of $($tickets.Count)" -ForegroundColor Green
