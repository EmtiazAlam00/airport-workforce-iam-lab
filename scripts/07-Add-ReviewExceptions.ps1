<#
Plants realistic access problems so the review has something to find:
old access handed back after a role change, and admin accounts with no owner.
Expired contractors need no planting, because the HR data already has three.
The review script (08) never reads this file's data.
#>
$ErrorActionPreference = 'Stop'
Import-Module "$PSScriptRoot/../src/AirportIam.psm1" -Force
Connect-Lab 'User.ReadWrite.All', 'Group.ReadWrite.All', 'RoleManagement.ReadWrite.Directory'
$cfg = Get-LabConfig; $groups = Get-LabGroupMap; $users = Get-LabUsers
foreach ($x in Get-LabData 'review-exceptions') {
    if ($x.Kind -eq 'StaleAccess') {
        $id = ($users | Where-Object employeeId -eq $x.EmployeeId).id
    } else {
        $upn = "$($x.AccountName)@$($cfg.Domain)"
        $id = ($users | Where-Object userPrincipalName -eq $upn).id
        if (-not $id) {
            $id = (Invoke-Lab POST '/users' @{
                accountEnabled = $true; displayName = $x.AccountName; userPrincipalName = $upn; mailNickname = $x.AccountName
                companyName = Get-LabTag; usageLocation = 'CA'; jobTitle = 'Admin account'
                passwordProfile = @{ forceChangePasswordNextSignIn = $true; password = New-LabPassword }
            }).id
        }
    }
    if (-not $id) { throw "No account for $($x.EmployeeId). Run scripts 02 to 04 first." }
    Add-LabMember $groups[$x.Group] $id
    Write-Host "Planted: $($x.Story)"
}
