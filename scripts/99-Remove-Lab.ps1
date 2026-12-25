<# Deletes the lab's policies, users and groups. Touches only objects this lab created. Asks first. #>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')] param()
$ErrorActionPreference = 'Stop'
Import-Module "$PSScriptRoot/../src/AirportIam.psm1" -Force
Connect-Lab 'Directory.AccessAsUser.All', 'User.ReadWrite.All', 'Group.ReadWrite.All', 'RoleManagement.ReadWrite.Directory', 'Policy.Read.All', 'Policy.ReadWrite.ConditionalAccess'
$tag = Get-LabTag; $ca = '/identity/conditionalAccess'
$policies = @(Get-LabAll "$ca/policies" | Where-Object displayName -like 'LAB-CA*')
$locations = @(Get-LabAll "$ca/namedLocations" | Where-Object displayName -eq 'LAB-Canada')
$users = @(Get-LabUsers | Where-Object companyName -eq $tag)
$groups = @(Get-LabAll "/groups?`$top=999&`$select=id,displayName,description" | Where-Object description -eq $tag)
if (-not $PSCmdlet.ShouldProcess("$($policies.Count) policies, $($users.Count) users, $($groups.Count) groups", 'DELETE')) { return }
foreach ($p in $policies)  { Invoke-Lab DELETE "$ca/policies/$($p.id)" | Out-Null }
foreach ($l in $locations) { Invoke-Lab DELETE "$ca/namedLocations/$($l.id)" -Retries 4 | Out-Null }
foreach ($u in $users)     { Invoke-Lab DELETE "/users/$($u.id)" | Out-Null }
foreach ($x in $groups)    { Invoke-Lab DELETE "/groups/$($x.id)" | Out-Null }
Write-Host 'Lab removed. If you want protection back on, re-enable security defaults.' -ForegroundColor Green
