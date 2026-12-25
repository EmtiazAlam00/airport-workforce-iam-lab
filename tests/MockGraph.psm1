# A small in-memory stand-in for Microsoft Graph, so the logic can be tested without a tenant.
# It covers only the calls this lab makes. Results from it are NOT lab evidence.
$script:U = [ordered]@{}; $script:G = [ordered]@{}; $script:P = [ordered]@{}; $script:Loc = [ordered]@{}; $script:Ra = @(); $script:Tenant = 'mock-tenant'
$script:SecurityDefaults = $true
function Reset-Mock($BreakGlassUpn) {
    $id = [guid]::NewGuid().ToString()
    $script:U[$id] = @{ id = $id; userPrincipalName = $BreakGlassUpn; displayName = 'Break glass'; accountEnabled = $true; companyName = $null; manager = $null }
}
function Set-MockSecurityDefaults($v) { $script:SecurityDefaults = $v }
function Get-MockState { @{ Users = $script:U; Groups = $script:G; Policies = $script:P } }
function Connect-MgGraph { param($TenantId, $Scopes, [switch]$NoWelcome) $script:Tenant = $TenantId }
function Get-MgContext { [pscustomobject]@{ TenantId = $script:Tenant; Account = 'mock' } }
function Invoke-MgGraphRequest {
    param($Method, $Uri, $OutputType, $Body, $ContentType)
    $path = ($Uri -split '\?')[0] -replace '^/v1\.0', ''
    $b = if ($Body) { $Body | ConvertFrom-Json -AsHashtable }
    $obj = { param($x) $x | ConvertTo-Json -Depth 12 | ConvertFrom-Json }
    $list = { param($x) $j = @($x | ForEach-Object { & $obj $_ }); [pscustomobject]@{ value = $j } }
    $id = [guid]::NewGuid().ToString()
    switch -Regex ("$Method $path") {
        '^GET /users$'   {
            # Two pages, to exercise paging.
            $all = @($script:U.Values)
            if ($Uri -match 'skip=1') { return & $list ($all | Select-Object -Skip 50) }
            $r = & $list ($all | Select-Object -First 50)
            if ($all.Count -gt 50) { $r | Add-Member '@odata.nextLink' 'https://graph.microsoft.com/v1.0/users?skip=1' }
            return $r
        }
        '^POST /users$'  {
            if ($script:U.Values | Where-Object { $_.userPrincipalName -eq $b.userPrincipalName }) { throw 'userPrincipalName already exists' }
            if ($b.passwordProfile.password.Length -lt 12) { throw 'weak password' }
            $b.Remove('passwordProfile'); $b.id = $id; $b.manager = $null; $script:U[$id] = $b; return & $obj $b
        }
        '^GET /users/([^/]+)$'    { return & $obj $script:U[$Matches[1]] }
        '^PATCH /users/([^/]+)$'  { foreach ($k in $b.Keys) { $script:U[$Matches[1]][$k] = $b[$k] }; return }
        '^DELETE /users/([^/]+)$' { $x = $Matches[1]; $script:U.Remove($x); foreach ($g in $script:G.Values) { [void]$g.members.Remove($x) }; return }
        '^PUT /users/([^/]+)/manager/\$ref$' { $m = ($b.'@odata.id' -split '/')[-1]; if (-not $script:U.Contains($m)) { throw 'manager 404' }; $script:U[$Matches[1]].manager = $m; return }
        '^GET /users/([^/]+)/manager$' { $m = $script:U[$Matches[1]].manager; if (-not $m) { throw '404 NotFound' }; return & $obj $script:U[$m] }
        '^GET /users/([^/]+)/directReports$' { $x = $Matches[1]; return & $list ($script:U.Values | Where-Object { $_.manager -eq $x }) }
        '^GET /users/([^/]+)/memberOf$' { $x = $Matches[1]; return & $list ($script:G.Values | Where-Object { $_.members.Contains($x) } | ForEach-Object { @{ id = $_.id; displayName = $_.displayName } }) }
        '^POST /users/[^/]+/revokeSignInSessions$' { return [pscustomobject]@{ value = $true } }
        '^POST /users/[^/]+/authentication/temporaryAccessPassMethods$' { return [pscustomobject]@{ temporaryAccessPass = 'MOCK-PASS' } }
        '^GET /groups$'  { return & $list ($script:G.Values | ForEach-Object { @{ id = $_.id; displayName = $_.displayName; description = $_.description } }) }
        '^POST /groups$' { $b.id = $id; $b.members = [Collections.Generic.HashSet[string]]::new(); $script:G[$id] = $b; return [pscustomobject]@{ id = $id } }
        '^DELETE /groups/([^/]+)$' { $script:G.Remove($Matches[1]); return }
        '^GET /groups/([^/]+)/members$' { return & $list ($script:G[$Matches[1]].members | ForEach-Object { @{ id = $_ } }) }
        '^POST /groups/([^/]+)/members/\$ref$' { if (-not $script:G[$Matches[1]].members.Add(($b.'@odata.id' -split '/')[-1])) { throw 'One or more added object references already exist' }; return }
        '^DELETE /groups/([^/]+)/members/([^/]+)/\$ref$' { if (-not $script:G[$Matches[1]].members.Remove($Matches[2])) { throw '404 member' }; return }
        '^GET /roleManagement/directory/roleAssignments$'  { return & $list $script:Ra }
        '^POST /roleManagement/directory/roleAssignments$' { $script:Ra += $b; return }
        '^PATCH /policies/authenticationMethodsPolicy/' { return }
        '^GET /policies/identitySecurityDefaultsEnforcementPolicy$' { return [pscustomobject]@{ isEnabled = $script:SecurityDefaults } }
        '^GET /identity/conditionalAccess/policies$'  { return & $list $script:P.Values }
        '^POST /identity/conditionalAccess/policies$' { $b.id = $id; $script:P[$id] = $b; return & $obj $b }
        '^PATCH /identity/conditionalAccess/policies/([^/]+)$' { foreach ($k in $b.Keys) { $script:P[$Matches[1]][$k] = $b[$k] }; return }
        '^DELETE /identity/conditionalAccess/policies/([^/]+)$' { $script:P.Remove($Matches[1]); return }
        '^GET /identity/conditionalAccess/namedLocations$'  { return & $list $script:Loc.Values }
        '^POST /identity/conditionalAccess/namedLocations$' { $b.id = $id; $script:Loc[$id] = $b; return & $obj $b }
        '^DELETE /identity/conditionalAccess/namedLocations/([^/]+)$' { $script:Loc.Remove($Matches[1]); return }
        default { throw "MockGraph has no route for $Method $path" }
    }
}
Export-ModuleMember -Function *
