$ErrorActionPreference = 'Stop'
$env:PSModulePath = "$([IO.Path]::Combine($PSHOME, 'Modules'));$env:PSModulePath"

if (-not (Get-Command node.exe -ErrorAction SilentlyContinue)) {
    & winget.exe install --id OpenJS.NodeJS.LTS --exact --source winget --accept-source-agreements --accept-package-agreements --disable-interactivity
    if ($LASTEXITCODE -ne 0) { throw 'Node.js LTS konnte nicht installiert werden.' }
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' +
        [Environment]::GetEnvironmentVariable('Path', 'User') + ';' + $env:Path
}
if ([int](& node.exe -p "process.versions.node.split('.')[0]") -lt 22) {
    throw 'Penpot braucht Node.js ab Version 22. Bitte Node.js LTS aktualisieren.'
}
& npm.cmd --prefix $PSScriptRoot ci --ignore-scripts --no-audit --no-fund
if ($LASTEXITCODE -ne 0) { throw 'Penpot-Installation fehlgeschlagen.' }
& node.exe (Join-Path $PSScriptRoot 'cli.mjs') schema penpot_update_shapes | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'Penpot-Werkzeugtest fehlgeschlagen.' }
Write-Host 'Penpot bereit. Werkzeuge mit node scripts/penpot/cli.mjs anzeigen.'
