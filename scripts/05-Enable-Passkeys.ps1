<#
Turns on passkeys and Temporary Access Pass, then issues a one-time pass to each pilot user.
The pass is shown on screen only. Do not screenshot it or save it.
Example: ./scripts/05-Enable-Passkeys.ps1 -PilotUpn user1@yourtenant.onmicrosoft.com, adm-user2@yourtenant.onmicrosoft.com
#>
param([Parameter(Mandatory)][string[]]$PilotUpn)
$ErrorActionPreference = 'Stop'
Import-Module "$PSScriptRoot/../src/AirportIam.psm1" -Force
Connect-Lab 'User.Read.All', 'Policy.ReadWrite.AuthenticationMethod', 'UserAuthenticationMethod.ReadWrite.All'
$base = '/policies/authenticationMethodsPolicy/authenticationMethodConfigurations'

Invoke-Lab PATCH "$base/fido2" @{
    '@odata.type' = '#microsoft.graph.fido2AuthenticationMethodConfiguration'
    state = 'enabled'; isSelfServiceRegistrationAllowed = $true
} | Out-Null
Invoke-Lab PATCH "$base/temporaryAccessPass" @{
    '@odata.type' = '#microsoft.graph.temporaryAccessPassAuthenticationMethodConfiguration'; state = 'enabled'
} | Out-Null

$users = Get-LabUsers
foreach ($upn in $PilotUpn) {
    $u = $users | Where-Object { $_.userPrincipalName -eq $upn -and $_.companyName -eq (Get-LabTag) }
    if (-not $u) { Write-Warning "$upn is not a lab account, skipped"; continue }
    $tap = Invoke-Lab POST "/users/$($u.id)/authentication/temporaryAccessPassMethods" @{ lifetimeInMinutes = 60; isUsableOnce = $false } -Retries 4
    Write-Host ("{0}  pass: {1}  (60 minutes)" -f $upn, $tap.temporaryAccessPass) -ForegroundColor Yellow
}
Write-Host 'In a private browser window, sign in as each user at https://mysignins.microsoft.com/security-info and add a passkey.'
