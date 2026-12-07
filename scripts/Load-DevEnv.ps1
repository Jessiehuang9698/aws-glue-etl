# Load non-secret Terraform inputs into this PowerShell process. Do not evaluate .env as code.
$root = Split-Path -Parent $PSScriptRoot
$branch = git -C $root branch --show-current
if ($LASTEXITCODE -ne 0 -or -not $branch -or $branch -eq 'main') {
    throw 'Load DEV settings only on a named, non-main branch.'
}
$expected = @{
    TF_VAR_runtime_role_name    = 'dev_broker_etl_runtime'
    TF_VAR_deployment_role_name = 'dev_broker_etl_deploy'
}
$found = @{}
foreach ($line in (Get-Content -LiteralPath (Join-Path $root '.env') -ErrorAction Stop)) {
    if ($line -match '^\s*(#.*)?$') { continue }
    if ($line -cnotmatch '^(TF_VAR_[a-z_]+)=([A-Za-z0-9_]+)$') { throw 'Malformed DEV environment entry.' }
    $key, $value = $Matches[1], $Matches[2]
    if ($key -cnotin $expected.Keys -or $expected[$key] -cne $value -or $found.ContainsKey($key)) {
        throw 'Unexpected or duplicate DEV environment entry.'
    }
    $found[$key] = $value
}
if ($found.Count -ne $expected.Count) { throw 'Missing required DEV role settings.' }
foreach ($key in $found.Keys) { [Environment]::SetEnvironmentVariable($key, $found[$key], 'Process') }