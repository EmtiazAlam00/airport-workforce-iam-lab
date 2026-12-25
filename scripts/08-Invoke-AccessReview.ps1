<#
Compares live Entra ID access with the current HR roster and the role matrix, then writes a review file.
You fill in the Decision column yourself. Changes nothing in the tenant.
#>
param([datetime]$AsOf = (Get-Date).Date, [string]$OutFile = 'access-review.csv')
$ErrorActionPreference = 'Stop'
Import-Module "$PSScriptRoot/../src/AirportIam.psm1" -Force
$out = Get-EvidencePath $OutFile
if ((Test-Path $out) -and (Import-Csv $out | Where-Object Decision)) {
    throw "$OutFile already holds your decisions. Use -OutFile access-review-after.csv for a second run."
}
Connect-Lab 'User.Read.All', 'Group.Read.All'
$roles = Get-RoleMap; $groups = Get-LabGroupMap
$hr = @{}; Get-LabData 'hr-roster-current' | ForEach-Object { $hr[$_.EmployeeId] = $_ }
$users = @(Get-LabUsers | Where-Object companyName -eq (Get-LabTag))
$privileged = @(Get-LabAll "/groups/$($groups['SG-PRIV-IT-Admins'])/members?`$select=id" | ForEach-Object id)
$script:rows = [Collections.Generic.List[object]]::new()

function Add-Finding($Rule, $Severity, $User, $Item, $Evidence) {
    $script:rows.Add([pscustomobject][ordered]@{
        ReviewId = 'AR-{0:000}' -f ($script:rows.Count + 1); Rule = $Rule; Severity = $Severity
        UserPrincipalName = $User.userPrincipalName; Department = $User.department; JobTitle = $User.jobTitle
        Item = $Item; Evidence = $Evidence; Decision = ''; Reviewer = ''; Comment = ''
    })
}

$n = 0
foreach ($u in $users | Sort-Object userPrincipalName) {
    Write-Progress 'Reviewing access' $u.userPrincipalName -PercentComplete (100 * $n++ / $users.Count)

    if ($u.id -in $privileged -or $u.userPrincipalName -like 'adm-*') {
        if (-not $u.accountEnabled) { continue }
        $owner = Get-Manager $u.id
        if (-not $owner) { Add-Finding 'Unowned admin account' 'High' $u 'SG-PRIV-IT-Admins' 'Enabled admin account with no owner recorded' }
        elseif (-not $owner.accountEnabled) { Add-Finding 'Unowned admin account' 'High' $u 'SG-PRIV-IT-Admins' "Owner $($owner.userPrincipalName) is disabled" }
        continue
    }

    $p = if ($u.employeeId) { $hr[$u.employeeId] }
    if (-not $p) { Add-Finding 'Account not in HR' 'High' $u 'Account' 'No matching employee ID in the HR roster'; continue }

    if ($p.Status -eq 'Terminated') {
        if ($u.accountEnabled) { Add-Finding 'Leaver still enabled' 'High' $u 'Account' 'HR status is Terminated' }
        foreach ($g in Get-UserGroups $u.id) { Add-Finding 'Leaver still has access' 'High' $u $g 'HR status is Terminated' }
        continue
    }
    if ($p.ContractEndDate -and [datetime]$p.ContractEndDate -lt $AsOf -and $u.accountEnabled) {
        Add-Finding 'Expired contractor' 'High' $u 'Account' "Contract ended $($p.ContractEndDate), $(($AsOf - [datetime]$p.ContractEndDate).Days) days ago. Account still enabled"
    }
    $want = $roles[$p.Role].Groups; $have = Get-UserGroups $u.id
    foreach ($g in $have | Where-Object { $_ -notin $want }) { Add-Finding 'Access does not match role' 'Medium' $u $g "Current role is $($p.Role), which does not include this group" }
    if (-not $u.accountEnabled) { continue }   # a disabled account is not missing anything
    foreach ($g in $want | Where-Object { $_ -notin $have }) { Add-Finding 'Missing access' 'Low' $u $g "Role $($p.Role) should include this group" }
}
Write-Progress 'Reviewing access' -Completed

if ($rows.Count) { $rows | Export-Csv $out -Encoding utf8 }
else { 'ReviewId,Rule,Severity,UserPrincipalName,Department,JobTitle,Item,Evidence,Decision,Reviewer,Comment' | Set-Content $out }
Write-Host "Reviewed $($users.Count) accounts as of $($AsOf.ToString('yyyy-MM-dd')). Findings: $($rows.Count)" -ForegroundColor Green
$rows | Group-Object Rule | Select-Object Count, Name | Format-Table -AutoSize | Out-Host
