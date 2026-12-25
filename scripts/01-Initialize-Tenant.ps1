<# Creates the groups from the role matrix, the privileged group and the break-glass exclusion group. #>
param([switch]$Force)
$ErrorActionPreference = 'Stop'
Import-Module "$PSScriptRoot/../src/AirportIam.psm1" -Force
Connect-Lab 'User.Read.All', 'Group.ReadWrite.All', 'RoleManagement.ReadWrite.Directory'
$cfg = Get-LabConfig

$others = @(Get-LabUsers | Where-Object companyName -ne (Get-LabTag))
if ($others.Count -gt 10 -and -not $Force) {
    throw "This tenant has $($others.Count) accounts that are not part of the lab. Use an empty lab tenant. (-Force overrides.)"
}
$breakGlass = $others | Where-Object userPrincipalName -eq $cfg.BreakGlassUpn
if (-not $breakGlass) { throw "Create the break-glass account $($cfg.BreakGlassUpn) first (run guide, step 2)." }

$map = Get-LabGroupMap
$names = Get-LabData 'role-matrix' | ForEach-Object { $_.Groups -split ';' } | Sort-Object -Unique
foreach ($n in @($names) + 'SG-CA-BreakGlass-Exclude' + 'SG-PRIV-IT-Admins') {
    if ($map[$n]) { continue }
    $body = @{ displayName = $n; mailNickname = $n; mailEnabled = $false; securityEnabled = $true; description = Get-LabTag }
    # Only a role-assignable group can hold a directory role. The setting is fixed at creation.
    if ($n -eq 'SG-PRIV-IT-Admins') { $body.isAssignableToRole = $true }
    $map[$n] = (Invoke-Lab POST '/groups' $body).id
    Write-Host "Created $n"
}
Add-LabMember $map['SG-CA-BreakGlass-Exclude'] $breakGlass.id

# Helpdesk Administrator: enough to make the group genuinely privileged without handing out Global Administrator.
$roleId = '729827e3-9c14-49f7-bb1b-9608f156bbb8'
$has = Get-LabAll "/roleManagement/directory/roleAssignments?`$filter=principalId%20eq%20'$($map['SG-PRIV-IT-Admins'])'" | Where-Object roleDefinitionId -eq $roleId
if (-not $has) {
    Invoke-Lab POST '/roleManagement/directory/roleAssignments' @{
        '@odata.type' = '#microsoft.graph.unifiedRoleAssignment'; roleDefinitionId = $roleId
        principalId = $map['SG-PRIV-IT-Admins']; directoryScopeId = '/'
    } -Retries 6 | Out-Null
}
Write-Host "Ready: $($map.Count) lab groups." -ForegroundColor Green
