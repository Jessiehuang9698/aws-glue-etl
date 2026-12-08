# Load non-secret Terraform inputs into this PowerShell process. Do not evaluate .env as code.
$root = Split-Path -Parent $PSScriptRoot
$branch = git -C $root branch --show-current
if ($LASTEXITCODE -ne 0 -or -not $branch -or $branch -eq 'main') {
    throw 'Load DEV settings only on a named, non-main branch.'
}
$expected = @{
    TF_VAR_runtime_role_name    = 'dev_broker_etl_runtime'
    TF_VAR_deployment_role_name = 'dev_broker_etl_deploy'
    AWS_PROFILE                 = 'dev-deploy'
}
$found = @{}
foreach ($line in (Get-Content -LiteralPath (Join-Path $root '.env') -ErrorAction Stop)) {
    if ($line -match '^\s*(#.*)?$') { continue }
    if ($line -cnotmatch '^([A-Z][A-Z0-9_]*|TF_VAR_[a-z_]+)=([A-Za-z0-9_-]+)$') { throw 'Malformed DEV environment entry.' }
    $key, $value = $Matches[1], $Matches[2]
    if ($key -cnotin $expected.Keys -or $expected[$key] -cne $value -or $found.ContainsKey($key)) {
        throw 'Unexpected or duplicate DEV environment entry.'
    }
    $found[$key] = $value
}
if ($found.Count -ne $expected.Count) { throw 'Missing required DEV role settings.' }

$credentialOverrides = @('AWS_ACCESS_KEY_ID', 'AWS_SECRET_ACCESS_KEY', 'AWS_SESSION_TOKEN', 'AWS_SECURITY_TOKEN')
$activeOverrides = $credentialOverrides | Where-Object { [Environment]::GetEnvironmentVariable($_, 'Process') }
if ($activeOverrides) {
    throw "Explicit AWS credential variables override the dev-deploy profile: $($activeOverrides -join ', '). Start a clean shell or remove them first."
}

foreach ($key in $found.Keys) { [Environment]::SetEnvironmentVariable($key, $found[$key], 'Process') }
[Environment]::SetEnvironmentVariable('AWS_DEFAULT_PROFILE', $found.AWS_PROFILE, 'Process')
[Environment]::SetEnvironmentVariable('AWS_SDK_LOAD_CONFIG', '1', 'Process')

$identity = aws sts get-caller-identity --profile $found.AWS_PROFILE --output json | ConvertFrom-Json
if ($LASTEXITCODE -ne 0) { throw 'Unable to assume the configured DEV deployment profile.' }
$expectedArnPrefix = "arn:aws:sts::730335571595:assumed-role/dev_broker_etl_deploy/"
if (-not $identity.Arn.StartsWith($expectedArnPrefix, [System.StringComparison]::Ordinal)) {
    throw "The DEV profile resolved to an unexpected identity: $($identity.Arn)"
}

Write-Host "Loaded DEV AWS profile '$($found.AWS_PROFILE)' as $($identity.Arn)"