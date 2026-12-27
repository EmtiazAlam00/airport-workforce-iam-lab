# Shared functions for the Airport Workforce IAM Lab.
# Every Graph call goes through Invoke-MgGraphRequest, so the only module needed
# is Microsoft.Graph.Authentication.

$script:Root    = Split-Path $PSScriptRoot -Parent
$script:LabTag  = 'Airport Workforce IAM Lab (fictional)'
$script:Special = 'SG-PRIV-IT-Admins', 'SG-CA-BreakGlass-Exclude'

function Get-LabTag { $script:LabTag }

function Get-LabConfig {
    $path = if ($env:IAMLAB_CONFIG) { $env:IAMLAB_CONFIG } else { Join-Path $script:Root 'config.json' }
    if (-not (Test-Path $path)) { throw 'config.json not found. Copy config.example.json to config.json and fill it in.' }
    Get-Content $path -Raw | ConvertFrom-Json
}

function Get-LabData([Parameter(Mandatory)][string]$Name) {
    @(Import-Csv (Join-Path $script:Root "data/$Name.csv"))
}

function Get-EvidencePath([Parameter(Mandatory)][string]$File) {
    $dir = if ($env:IAMLAB_EVIDENCE) { $env:IAMLAB_EVIDENCE } else { Join-Path $script:Root 'evidence' }
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory $dir | Out-Null }
    Join-Path $dir $File
}

function Connect-Lab([Parameter(Mandatory)][string[]]$Scopes) {
    # Each script asks only for the scopes it needs, and stops if it is
    # pointed at any tenant other than the one in config.json.
    $cfg = Get-LabConfig
    if (-not (Get-Command Invoke-MgGraphRequest -ErrorAction SilentlyContinue)) {
        throw 'Run: Install-Module Microsoft.Graph.Authentication -Scope CurrentUser'
    }
    Connect-MgGraph -TenantId $cfg.TenantId -Scopes $Scopes -NoWelcome
    $ctx = Get-MgContext
    if ($ctx.TenantId -ne $cfg.TenantId) { throw "Connected to tenant $($ctx.TenantId), expected $($cfg.TenantId)." }
    Write-Host "Connected to $($cfg.Domain) as $($ctx.Account)" -ForegroundColor Cyan
}

function Invoke-Lab {
    param([string]$Method = 'GET', [Parameter(Mandatory)][string]$Uri, $Body, [int]$Retries = 0)
    $p = @{ Method = $Method; Uri = "/v1.0$Uri"; OutputType = 'PSObject' }
    if ($null -ne $Body) { $p.Body = ($Body | ConvertTo-Json -Depth 10); $p.ContentType = 'application/json' }
    for ($i = 0; ; $i++) {
        try { return Invoke-MgGraphRequest @p }
        catch {
            # New objects take a few seconds to appear everywhere in Entra ID.
            if ($i -ge $Retries -or "$_ $($_.ErrorDetails)" -match 'already exist') { throw }
            Start-Sleep -Seconds (3 * ($i + 1))
        }
    }
}

function Get-LabAll([Parameter(Mandatory)][string]$Uri) {
    $next = $Uri
    while ($next) {
        $r = Invoke-Lab -Uri $next
        $r.value
        $next = if ($r.'@odata.nextLink') { $r.'@odata.nextLink' -replace '^https://graph\.microsoft\.com/v1\.0', '' }
    }
}

function New-LabPassword {
    # Random and never displayed or saved. Test users sign in with a Temporary Access Pass.
    $sets = 'ABCDEFGHJKLMNPQRSTUVWXYZ', 'abcdefghijkmnopqrstuvwxyz', '23456789', '!@#%*-_=+'
    $all = $sets -join ''
    $c = foreach ($s in $sets) { $s[[Security.Cryptography.RandomNumberGenerator]::GetInt32($s.Length)] }
    $c += foreach ($n in 1..28) { $all[[Security.Cryptography.RandomNumberGenerator]::GetInt32($all.Length)] }
    -join $c
}

function Get-LabUsers {
    @(Get-LabAll "/users?`$top=999&`$select=id,displayName,userPrincipalName,employeeId,employeeType,department,jobTitle,companyName,accountEnabled")
}

function Get-LabGroupMap {
    $map = @{}
    Get-LabAll "/groups?`$top=999&`$select=id,displayName" | Where-Object displayName -like 'SG-*' | ForEach-Object { $map[$_.displayName] = $_.id }
    $map
}

function Get-RoleMap {
    $map = @{}
    foreach ($r in Get-LabData 'role-matrix') {
        $map[$r.Role] = [pscustomobject]@{ Groups = $r.Groups -split ';'; HasAdmin = $r.HasAdminAccount -eq 'TRUE' }
    }
    $map
}

function Get-UserGroups([Parameter(Mandatory)][string]$UserId) {
    @(Get-LabAll "/users/$UserId/memberOf?`$select=id,displayName" | Where-Object displayName -like 'SG-*' | ForEach-Object displayName | Sort-Object)
}

function Set-UserAccess {
    # Makes a user's role groups match the target. Old access is removed BEFORE
    # new access is added, so nobody holds both roles at once.
    param([string]$UserId, [string[]]$Target, [hashtable]$GroupMap)
    $current = @(Get-UserGroups $UserId | Where-Object { $_ -notin $script:Special })
    $remove = @($current | Where-Object { $_ -notin $Target })
    $add    = @($Target | Where-Object { $_ -notin $current })
    foreach ($g in $remove) { Remove-LabMember $GroupMap[$g] $UserId }
    foreach ($g in $add) {
        if (-not $GroupMap[$g]) { throw "Group $g does not exist. Run 01-Initialize-Tenant.ps1." }
        Add-LabMember $GroupMap[$g] $UserId
    }
    [pscustomobject]@{ Removed = $remove; Added = $add }
}

function Add-LabMember([string]$GroupId, [string]$UserId) {
    try {
        Invoke-Lab POST "/groups/$GroupId/members/`$ref" @{ '@odata.id' = "https://graph.microsoft.com/v1.0/directoryObjects/$UserId" } -Retries 4 | Out-Null
    } catch { if ("$_ $($_.ErrorDetails)" -notmatch 'already exist') { throw } }
}

function Remove-LabMember([string]$GroupId, [string]$UserId) {
    Invoke-Lab DELETE "/groups/$GroupId/members/$UserId/`$ref" -Retries 2 | Out-Null
}

function Test-UserAccess {
    # Reads the result back from Entra ID instead of trusting that the change worked.
    param([string]$UserId, [string[]]$Expected, [int]$Tries = 6)
    foreach ($n in 1..$Tries) {
        $actual = @(Get-UserGroups $UserId | Where-Object { $_ -notin $script:Special })
        if (-not (Compare-Object @($Expected) $actual)) { return $true }
        if ($n -lt $Tries) { Start-Sleep -Seconds (2 * $n) }
    }
    $false
}

function Test-Approval($Ticket) {
    # Returns nothing when the ticket may proceed, otherwise the reason it is blocked.
    if ($Ticket.Status -ne 'Approved')              { return "Status is $($Ticket.Status)" }
    if (-not $Ticket.Approver -or -not $Ticket.ApprovedOn) { return 'Approver or approval date missing' }
    if ($Ticket.Approver -eq $Ticket.RequestedBy)   { return 'Requester approved their own request' }
    if ([datetime]$Ticket.ApprovedOn -gt [datetime]$Ticket.EffectiveDate) { return 'Approved after the effective date' }
}

function Test-Contract($Person, [datetime]$AsOf = (Get-Date).Date) {
    # Returns nothing when the person may have an account, otherwise the reason they may not.
    if ($Person.EmploymentType -ne 'Contractor') { return }
    if (-not $Person.ContractEndDate) { return 'Contractor has no contract end date' }
    if ([datetime]$Person.ContractEndDate -lt $AsOf) { return "Contract ended $($Person.ContractEndDate)" }
}

function Get-OpenTickets([Parameter(Mandatory)][string]$Type) {
    # Skips tickets already closed, and logs any that fail the approval or contract check.
    $log = Get-EvidencePath 'closure-log.csv'
    $done = @(if (Test-Path $log) { Import-Csv $log })
    $hr = @{}; if ($Type -eq 'Joiner') { Get-LabData 'hr-roster-day0' | ForEach-Object { $hr[$_.EmployeeId] = $_ } }
    foreach ($t in Get-LabData 'jml-tickets' | Where-Object Type -eq $Type) {
        if ($done | Where-Object { $_.TicketId -eq $t.TicketId -and $_.Result -eq 'Closed' }) { continue }
        $why = Test-Approval $t
        if (-not $why -and $Type -eq 'Joiner') { $why = Test-Contract $hr[$t.EmployeeId] }
        if ($why) {
            Write-Warning "$($t.TicketId) blocked: $why"
            if (-not ($done | Where-Object TicketId -eq $t.TicketId)) { Write-Closure $t -Result 'Blocked' -Note $why }
            continue
        }
        $t
    }
}

function Write-Closure {
    param($Ticket, [string]$Upn, [string[]]$Removed, [string[]]$Added, [string]$Verified = 'n/a',
          [ValidateSet('Closed', 'Failed', 'Blocked')][string]$Result, [string]$Note)
    [pscustomobject][ordered]@{
        TicketId = $Ticket.TicketId; Type = $Ticket.Type; EmployeeId = $Ticket.EmployeeId; UserPrincipalName = $Upn
        Approver = $Ticket.Approver; ApprovedOn = $Ticket.ApprovedOn
        ClosedAtUtc = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm:ss')
        AccessRemoved = $Removed -join '; '; AccessAdded = $Added -join '; '
        VerifiedInEntra = $Verified; Result = $Result; Note = $Note
    } | Export-Csv (Get-EvidencePath 'closure-log.csv') -Append -Encoding utf8
}

function Set-Manager([string]$UserId, [string]$ManagerId) {
    Invoke-Lab PUT "/users/$UserId/manager/`$ref" @{ '@odata.id' = "https://graph.microsoft.com/v1.0/users/$ManagerId" } -Retries 4 | Out-Null
}

function Get-Manager([string]$UserId) {
    # Returns nothing when the account has no manager. Any other error is raised.
    try { Invoke-Lab GET "/users/$UserId/manager?`$select=id,displayName,userPrincipalName,accountEnabled" }
    catch { if ("$_ $($_.ErrorDetails)" -notmatch '404|NotFound|ResourceNotFound') { throw } }
}

function Disable-LabUser([string]$UserId) {
    Invoke-Lab PATCH "/users/$UserId" @{ accountEnabled = $false } | Out-Null
    Invoke-Lab POST "/users/$UserId/revokeSignInSessions" | Out-Null
}

function Test-Disabled([string]$UserId, [int]$Tries = 5) {
    foreach ($n in 1..$Tries) {
        if (-not (Invoke-Lab GET "/users/$UserId`?`$select=id,accountEnabled").accountEnabled) { return $true }
        if ($n -lt $Tries) { Start-Sleep -Seconds (2 * $n) }
    }
    $false
}

Export-ModuleMember -Function *
