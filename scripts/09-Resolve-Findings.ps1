<#
Carries out the decisions you typed into evidence/access-review.csv.
  Remove  = take the account out of the group in the Item column
  Disable = disable the account, revoke sessions and remove its groups
  Accept  = leave as is (a Comment is required)
Rows with no decision are left alone. Afterwards run 08 again with -OutFile access-review-after.csv.
#>
$ErrorActionPreference = 'Stop'
Import-Module "$PSScriptRoot/../src/AirportIam.psm1" -Force
$file = Get-EvidencePath 'access-review.csv'
$rows = @(Import-Csv $file | Where-Object Decision)
if (-not $rows) { throw 'No decisions found. Fill in the Decision and Reviewer columns first.' }
foreach ($r in $rows) {
    if ($r.Decision -notin 'Remove', 'Disable', 'Accept') { throw "$($r.ReviewId): '$($r.Decision)' is not Remove, Disable or Accept" }
    if (-not $r.Reviewer) { throw "$($r.ReviewId): Reviewer is empty" }
    if ($r.Decision -eq 'Accept' -and -not $r.Comment) { throw "$($r.ReviewId): Accept needs a Comment saying why" }
    if ($r.Decision -eq 'Remove' -and $r.Item -notlike 'SG-*') { throw "$($r.ReviewId): use Disable, because the item is an account" }
}
Connect-Lab 'Directory.AccessAsUser.All', 'User.ReadWrite.All', 'User.RevokeSessions.All', 'Group.ReadWrite.All', 'RoleManagement.ReadWrite.Directory'
$groups = Get-LabGroupMap; $users = Get-LabUsers
foreach ($r in $rows) {
    $u = $users | Where-Object { $_.userPrincipalName -eq $r.UserPrincipalName -and $_.companyName -eq (Get-LabTag) }
    if (-not $u) { throw "$($r.ReviewId): $($r.UserPrincipalName) is not a lab account" }
    $current = Get-UserGroups $u.id
    switch ($r.Decision) {
        'Remove'  { if ($r.Item -in $current) { Remove-LabMember $groups[$r.Item] $u.id } }
        'Disable' { Disable-LabUser $u.id; foreach ($g in $current) { Remove-LabMember $groups[$g] $u.id } }
    }
    [pscustomobject][ordered]@{
        ReviewId = $r.ReviewId; UserPrincipalName = $r.UserPrincipalName; Item = $r.Item; Decision = $r.Decision
        Reviewer = $r.Reviewer; ActionedAtUtc = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm:ss')
    } | Export-Csv (Get-EvidencePath 'remediation-log.csv') -Append -Encoding utf8
    Write-Host "$($r.ReviewId) $($r.Decision): $($r.UserPrincipalName)"
}
