# Give only this process tree the development management token.
param([ValidateSet('codex','supabase')][string]$Tool)
$ErrorActionPreference = 'Stop'
try {
    $env:SUPABASE_ACCESS_TOKEN = doppler secrets get SUPABASE_ACCESS_TOKEN --project einkaufsliste --config dev --plain --silent
    if ($LASTEXITCODE -ne 0 -or -not $env:SUPABASE_ACCESS_TOKEN) { throw 'Doppler login required.' }
    if ($Tool -eq 'codex') { & codex.cmd @args }
    else { & supabase @args }
    exit $LASTEXITCODE
} finally {
    Remove-Item Env:SUPABASE_ACCESS_TOKEN -ErrorAction SilentlyContinue
}
