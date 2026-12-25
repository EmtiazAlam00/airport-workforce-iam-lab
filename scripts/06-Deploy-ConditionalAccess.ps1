<#
Creates five Conditional Access policies in report-only mode.
Run again with -Enforce to switch them on after testing.
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param([switch]$Enforce)
$ErrorActionPreference = 'Stop'
Import-Module "$PSScriptRoot/../src/AirportIam.psm1" -Force
Connect-Lab 'User.Read.All', 'Group.Read.All', 'Policy.Read.All', 'Policy.ReadWrite.ConditionalAccess', 'Application.Read.All'
$g = Get-LabGroupMap
$exclude = $g['SG-CA-BreakGlass-Exclude']; $screening = $g['SG-DEPT-SecurityScreening']; $admins = $g['SG-PRIV-IT-Admins']
if (-not ($exclude -and $screening -and $admins)) { throw 'Groups are missing. Run 01-Initialize-Tenant.ps1.' }
if (-not @(Get-LabAll "/groups/$exclude/members?`$select=id")) { throw 'The break-glass group is empty. Stopping, because a bad policy could lock you out.' }

$state = 'enabledForReportingButNotEnforced'
if ($Enforce) {
    if ((Invoke-Lab GET '/policies/identitySecurityDefaultsEnforcementPolicy').isEnabled) {
        throw 'Security defaults are still on. Turn them off first (run guide, step 7), then run this again.'
    }
    if (-not $PSCmdlet.ShouldProcess('5 Conditional Access policies', 'ENFORCE')) { return }
    $state = 'enabled'
}

$locName = 'LAB-Canada'
$loc = Get-LabAll '/identity/conditionalAccess/namedLocations' | Where-Object displayName -eq $locName
if (-not $loc) {
    $loc = Invoke-Lab POST '/identity/conditionalAccess/namedLocations' @{
        '@odata.type' = '#microsoft.graph.countryNamedLocation'; displayName = $locName
        countriesAndRegions = @('CA'); includeUnknownCountriesAndRegions = $false
    }
}

$mfa = '00000000-0000-0000-0000-000000000002'                # built-in: multifactor authentication
$phishingResistant = '00000000-0000-0000-0000-000000000004'  # built-in: phishing-resistant MFA (passkeys)
function Strength($id) { @{ operator = 'OR'; builtInControls = @(); authenticationStrength = @{ id = $id } } }
function Session($hours) {
    @{
        signInFrequency   = @{ isEnabled = $true; type = 'hours'; value = $hours; authenticationType = 'primaryAndSecondaryAuthentication'; frequencyInterval = 'timeBased' }
        persistentBrowser = @{ isEnabled = $true; mode = 'never' }
    }
}
$allApps = @{ includeApplications = @('All') }
$block = @{ operator = 'OR'; builtInControls = @('block') }
$policies = @(
    @{ displayName = 'LAB-CA01 All users: require MFA'
       conditions = @{ clientAppTypes = @('all'); applications = $allApps; users = @{ includeUsers = @('All'); excludeGroups = @($exclude) } }
       grantControls = Strength $mfa }
    @{ displayName = 'LAB-CA02 Security screening: passkey, 8-hour session'
       conditions = @{ clientAppTypes = @('all'); applications = $allApps; users = @{ includeGroups = @($screening); excludeGroups = @($exclude) } }
       grantControls = Strength $phishingResistant; sessionControls = Session 8 }
    @{ displayName = 'LAB-CA03 IT admins: passkey, 1-hour session'
       conditions = @{ clientAppTypes = @('all'); applications = $allApps; users = @{ includeGroups = @($admins); excludeGroups = @($exclude) } }
       grantControls = Strength $phishingResistant; sessionControls = Session 1 }
    @{ displayName = 'LAB-CA04 All users: block legacy authentication'
       conditions = @{ clientAppTypes = @('exchangeActiveSync', 'other'); applications = $allApps; users = @{ includeUsers = @('All'); excludeGroups = @($exclude) } }
       grantControls = $block }
    @{ displayName = 'LAB-CA05 Screening and IT admins: block outside Canada'
       conditions = @{ clientAppTypes = @('all'); applications = $allApps; users = @{ includeGroups = @($screening, $admins); excludeGroups = @($exclude) }
                       locations = @{ includeLocations = @('All'); excludeLocations = @($loc.id) } }
       grantControls = $block }
)

$existing = @(Get-LabAll '/identity/conditionalAccess/policies')
foreach ($p in $policies) {
    $p.state = $state
    $old = $existing | Where-Object displayName -eq $p.displayName
    if ($old) { Invoke-Lab PATCH "/identity/conditionalAccess/policies/$($old.id)" $p | Out-Null }
    else { Invoke-Lab POST '/identity/conditionalAccess/policies' $p -Retries 4 | Out-Null }
    Write-Host "$($p.displayName)  [$state]"
}
Get-LabAll '/identity/conditionalAccess/policies' | Where-Object displayName -like 'LAB-CA*' |
    ConvertTo-Json -Depth 12 | Set-Content (Get-EvidencePath 'conditional-access-policies.json') -Encoding utf8
Write-Host 'Policy export saved to evidence/conditional-access-policies.json' -ForegroundColor Green
