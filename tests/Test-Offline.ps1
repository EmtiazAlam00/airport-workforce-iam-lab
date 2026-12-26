<# Runs the whole lab against MockGraph. No tenant or sign-in needed. Usage: pwsh ./tests/Test-Offline.ps1 #>
$ErrorActionPreference = 'Stop'
$tmp = Join-Path ([IO.Path]::GetTempPath()) "iamlab-$([guid]::NewGuid())"
New-Item -ItemType Directory $tmp | Out-Null
$oldConfig = $env:IAMLAB_CONFIG; $oldEvidence = $env:IAMLAB_EVIDENCE
$env:IAMLAB_CONFIG = Join-Path $tmp 'config.json'; $env:IAMLAB_EVIDENCE = $tmp
@{ TenantId = 'mock-tenant'; Domain = 'lab.example'; BreakGlassUpn = 'bg@lab.example' } | ConvertTo-Json | Set-Content $env:IAMLAB_CONFIG
Import-Module "$PSScriptRoot/MockGraph.psm1" -Force -Global
Reset-Mock 'bg@lab.example'
$joiners = @(Import-Csv "$PSScriptRoot/../data/jml-tickets.csv" | Where-Object { $_.Type -eq 'Joiner' -and $_.Status -eq 'Approved' }).Count
$s = "$PSScriptRoot/../scripts"; $script:bad = 0
function Check($Name, $Actual, $Expected) {
    $ok = "$Actual" -eq "$Expected"; if (-not $ok) { $script:bad++ }
    Write-Host ("{0}  {1} (got {2}, expected {3})" -f $(if ($ok) { 'PASS' } else { 'FAIL' }), $Name, $Actual, $Expected) -ForegroundColor $(if ($ok) { 'Green' } else { 'Red' })
}
function Log { Import-Csv (Join-Path $tmp 'closure-log.csv') }
function Fails([scriptblock]$b) { try { & $b *> $null; $false } catch { $true } }
try {
    & "$s/01-Initialize-Tenant.ps1" *> $null
    & "$s/02-Invoke-Joiner.ps1" *> $null
    Check 'Joiners closed' @(Log | Where-Object { $_.Type -eq 'Joiner' -and $_.Result -eq 'Closed' }).Count $joiners
    $before = @(Log).Count; & "$s/02-Invoke-Joiner.ps1" *> $null
    Check 'Re-running joiners changes nothing' @(Log).Count $before
    & "$s/03-Invoke-Mover.ps1" *> $null
    Check 'Movers closed' @(Log | Where-Object { $_.Type -eq 'Mover' -and $_.Result -eq 'Closed' }).Count 12
    Check 'Unapproved movers blocked' @(Log | Where-Object { $_.Type -eq 'Mover' -and $_.Result -eq 'Blocked' }).Count 2
    & "$s/04-Invoke-Leaver.ps1" *> $null
    Check 'Leavers closed' @(Log | Where-Object { $_.Type -eq 'Leaver' -and $_.Result -eq 'Closed' }).Count 8
    Check 'Disabled accounts (8 leavers + 1 admin account)' @((Get-MockState).Users.Values | Where-Object { -not $_.accountEnabled }).Count 9
    & "$s/08-Invoke-AccessReview.ps1" -AsOf 2026-10-01 -OutFile clean.csv *> $null
    Check 'Review is clean before problems are planted' @(Import-Csv "$tmp/clean.csv").Count 0

    & "$s/05-Enable-Passkeys.ps1" -PilotUpn (Log | Where-Object Result -eq 'Closed' | Select-Object -First 1).UserPrincipalName *> $null
    & "$s/06-Deploy-ConditionalAccess.ps1" *> $null
    Check 'Policies in report-only' @((Get-MockState).Policies.Values | Where-Object state -eq 'enabledForReportingButNotEnforced').Count 5
    Check 'Enforce refused while security defaults are on' (Fails { & "$s/06-Deploy-ConditionalAccess.ps1" -Enforce -Confirm:$false }) True
    Set-MockSecurityDefaults $false; & "$s/06-Deploy-ConditionalAccess.ps1" -Enforce -Confirm:$false *> $null
    Check 'Policies enforced, none duplicated' @((Get-MockState).Policies.Values | Where-Object state -eq 'enabled').Count 5
    $excl = @((Get-MockState).Policies.Values | Where-Object { $_.conditions.users.excludeGroups.Count -eq 1 }).Count
    Check 'Every policy excludes break-glass' $excl 5

    & "$s/07-Add-ReviewExceptions.ps1" *> $null
    & "$s/08-Invoke-AccessReview.ps1" -AsOf 2027-01-04 *> $null
    $r = @(Import-Csv "$tmp/access-review.csv")
    Check 'Stale access found' @($r | Where-Object Rule -eq 'Access does not match role').Count 4
    Check 'Expired contractors found' @($r | Where-Object Rule -eq 'Expired contractor').Count 3
    Check 'Unowned admin accounts found' @($r | Where-Object Rule -eq 'Unowned admin account').Count 2
    Check 'Nothing else flagged' $r.Count 9
    Check 'Remediation refused with no decisions' (Fails { & "$s/09-Resolve-Findings.ps1" }) True
    $r | ForEach-Object { $_.Reviewer = 'Test'; $_.Decision = if ($_.Rule -eq 'Access does not match role') { 'Remove' } else { 'Disable' } }
    $r | Export-Csv "$tmp/access-review.csv"
    & "$s/09-Resolve-Findings.ps1" *> $null
    Check 'Second run will not overwrite decisions' (Fails { & "$s/08-Invoke-AccessReview.ps1" }) True
    & "$s/08-Invoke-AccessReview.ps1" -AsOf 2027-01-04 -OutFile after.csv *> $null
    Check 'Findings left after remediation' @(Import-Csv "$tmp/after.csv").Count 0
    & "$s/99-Remove-Lab.ps1" -Confirm:$false *> $null
    Check 'Clean-up leaves only the break-glass account' (Get-MockState).Users.Count 1
} finally {
    $env:IAMLAB_CONFIG = $oldConfig; $env:IAMLAB_EVIDENCE = $oldEvidence
    if ($env:KEEP) { Write-Host $tmp } else { Remove-Item $tmp -Recurse -Force }
    Remove-Module MockGraph -ErrorAction SilentlyContinue
}
if ($script:bad) { Write-Host "$script:bad check(s) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All checks passed' -ForegroundColor Green
