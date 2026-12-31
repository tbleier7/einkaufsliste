# Bootstrap for a repository checkout or an extracted GitHub ZIP on Windows.
[CmdletBinding()]
param([switch] $PrerequisitesOnly)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Refresh-Path {
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' +
        [Environment]::GetEnvironmentVariable('Path', 'User') + ';' + $env:Path
}

try {
    if (-not $PrerequisitesOnly -and -not (Test-Path (Join-Path $PSScriptRoot 'justfile'))) {
        throw 'Fuer das vollstaendige Setup das Repository als ZIP entpacken oder klonen. Nur Git und just installieren: -PrerequisitesOnly.'
    }

    Refresh-Path
    foreach ($tool in @(
        @{ Command = 'git.exe'; Package = 'Git.Git' },
        @{ Command = 'just.exe'; Package = 'Casey.Just' }
    )) {
        if (Get-Command $tool.Command -ErrorAction SilentlyContinue) { continue }
        if (-not (Get-Command winget.exe -ErrorAction SilentlyContinue)) {
            throw 'WinGet fehlt. App Installer aus dem Microsoft Store installieren: https://apps.microsoft.com/detail/9nblggh4nns1 . Danach dieses Skript erneut starten.'
        }
        Write-Host "Installiere $($tool.Package) ..."
        & winget.exe install --id $tool.Package --exact --source winget `
            --accept-source-agreements --accept-package-agreements --disable-interactivity
        if ($LASTEXITCODE -ne 0) {
            throw "Installation von $($tool.Package) fehlgeschlagen (Exit $LASTEXITCODE)."
        }
        Refresh-Path
        if (-not (Get-Command $tool.Command -ErrorAction SilentlyContinue)) {
            throw "$($tool.Command) nach Installation nicht gefunden. Neues Terminal oeffnen und Skript wiederholen."
        }
    }

    Write-Host 'Git und just sind bereit.'
    if (-not $PrerequisitesOnly) {
        Push-Location $PSScriptRoot
        try {
            & just.exe setup
            if ($LASTEXITCODE -ne 0) { throw "just setup wurde mit Exit $LASTEXITCODE beendet. Hinweise oben beachten und Skript wiederholen." }
        } finally { Pop-Location }
    }
} catch {
    Write-Error $_.Exception.Message -ErrorAction Continue
    exit 1
}
