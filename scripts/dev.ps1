# Windows entry point for just recipes; no credentials are printed.
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('setup', 'doctor', 'deps', 'codegen', 'analyze', 'test', 'devices', 'emulator', 'run', 'acceptance')]
    [string] $Action,
    [ValidatePattern('^[a-zA-Z0-9._:-]+$')]
    [string] $Device
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
# A Windows PowerShell child can inherit PowerShell 7 module paths from just's caller.
# Resolve built-in modules from this engine before searching inherited paths.
$env:PSModulePath = "$([IO.Path]::Combine($PSHOME, 'Modules'));$env:PSModulePath"
$repoRoot = Split-Path $PSScriptRoot -Parent
$frontend = Join-Path $repoRoot 'frontend'
# Match .github/workflows/build.yml. Dart ships with Flutter.
$flutterVersion = '3.47.0'
$managedFlutter = Join-Path $env:LOCALAPPDATA "einkaufsliste\flutter-$flutterVersion"
$avdName = 'Einkaufsliste_API_34'

function Find-AndroidSdk {
    if ($env:ANDROID_HOME) { return $env:ANDROID_HOME }
    if ($env:ANDROID_SDK_ROOT) { return $env:ANDROID_SDK_ROOT }
    return (Join-Path $env:LOCALAPPDATA 'Android\Sdk')
}

function Install-AndroidCommandLineTools {
    param([string] $Sdk)
    # Pin a Java-17-compatible version; keep other installed versions intact.
    # Archive and checksum: https://dl.google.com/android/repository/repository2-1.xml
    $target = Join-Path $Sdk 'cmdline-tools\19.0'
    if (Test-Path (Join-Path $target 'bin\sdkmanager.bat')) { return $target }
    if (Test-Path $target) { throw "Unvollstaendige Android-Werkzeuge unter $target. Bitte pruefen; sie werden nicht ueberschrieben." }
    $downloadDir = Join-Path ([IO.Path]::GetTempPath()) ('einkaufsliste-android-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $downloadDir | Out-Null
    try {
        # Per-chunk progress rendering can stall large downloads in Windows PowerShell 5.1.
        $ProgressPreference = 'SilentlyContinue'
        $archive = Join-Path $downloadDir 'tools.zip'
        Write-Host 'Lade Android Command-line Tools 19.0 von Google ...'
        Invoke-WebRequest 'https://dl.google.com/android/repository/commandlinetools-win-13114758_latest.zip' -OutFile $archive -UseBasicParsing
        if ((Get-FileHash -LiteralPath $archive -Algorithm SHA1).Hash -ne '54a582f3bf73e04253602f2d1c80bd5868aac115') {
            throw 'Pruefsumme der Android Command-line Tools stimmt nicht.'
        }
        Expand-Archive -LiteralPath $archive -DestinationPath $downloadDir
        $unpacked = Join-Path $downloadDir 'cmdline-tools'
        if (-not (Test-Path (Join-Path $unpacked 'bin\sdkmanager.bat'))) { throw 'Android-Werkzeuge fehlen im Archiv.' }
        New-Item -ItemType Directory -Path (Split-Path $target -Parent) -Force | Out-Null
        Move-Item -LiteralPath $unpacked -Destination $target
        return $target
    } finally {
        # Only the freshly created, unique temporary download directory is removed.
        $resolvedDownloadDir = [IO.Path]::GetFullPath($downloadDir)
        $resolvedTempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
        if (-not $resolvedDownloadDir.StartsWith($resolvedTempRoot, [StringComparison]::OrdinalIgnoreCase)) {
            throw 'Temporaeres Downloadverzeichnis liegt ausserhalb des Temp-Verzeichnisses.'
        }
        Remove-Item -LiteralPath $downloadDir -Recurse -Force
    }
}

function Invoke-Checked {
    param([string] $Command, [string[]] $Arguments)
    & $Command @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "Befehl fehlgeschlagen (Exit ${LASTEXITCODE}): $Command"
    }
}

function Refresh-Path {
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' +
        [Environment]::GetEnvironmentVariable('Path', 'User') + ';' + $env:Path
}

function Install-Package {
    param([string] $Id)
    if (-not (Get-Command winget.exe -ErrorAction SilentlyContinue)) {
        throw 'winget fehlt. App Installer aus dem Microsoft Store installieren.'
    }
    Invoke-Checked 'winget.exe' @('install', '--id', $Id, '--exact', '--source', 'winget',
        '--accept-source-agreements', '--accept-package-agreements', '--disable-interactivity')
    Refresh-Path
}

function Find-Flutter {
    $candidate = Join-Path $managedFlutter 'bin\flutter.bat'
    if (Test-Path $candidate) { return $candidate }
    $existing = Get-Command flutter.bat -ErrorAction SilentlyContinue
    if ($existing) { return $existing.Source }
    return $null
}

function Test-FlutterVersion {
    param([string] $Path)
    $versionOutput = & $Path --version --machine
    if ($LASTEXITCODE -ne 0) {
        $versionOutput | Write-Host
        throw "Flutter-Versionsabfrage fehlgeschlagen (Exit $LASTEXITCODE): $Path"
    }
    # On a cold start flutter.bat can write Dart SDK extraction progress to stdout.
    $versionJson = [regex]::Match(($versionOutput -join "`n"), '(?ms)^\{.*?^\}')
    if (-not $versionJson.Success) {
        throw "Flutter-Versionsabfrage lieferte kein JSON: $Path"
    }
    return (($versionJson.Value | ConvertFrom-Json).frameworkVersion -eq $flutterVersion)
}

function Find-Jdk {
    # Prefer the same Java major as CI; never replace another installed JDK.
    $candidates = @()
    if ($env:JAVA_HOME) { $candidates += $env:JAVA_HOME }
    $candidates += @(Get-ChildItem (Join-Path $env:ProgramFiles 'Eclipse Adoptium') -Directory -Filter 'jdk-17*' -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending | Select-Object -ExpandProperty FullName)
    foreach ($candidate in $candidates) {
        $release = Join-Path $candidate 'release'
        if ((Test-Path (Join-Path $candidate 'bin\java.exe')) -and (Test-Path $release) -and
            ((Get-Content $release -Raw) -match 'JAVA_VERSION="17[.\"]')) {
            # A trailing backslash escapes the closing quote in flutter.bat on Windows.
            return $candidate.TrimEnd('\')
        }
    }
    return $null
}

function Assert-DartDefines {
    param([string] $Json)
    try { $config = ConvertFrom-Json -InputObject $Json }
    catch { throw 'dart_defines.json ist kein gueltiges JSON.' }
    if ($config -isnot [pscustomobject]) { throw 'dart_defines.json muss ein JSON-Objekt enthalten.' }
    if ($config.APP_ENV -ne 'dev') { throw 'Lokale Tests brauchen APP_ENV=dev.' }
    $keys = @('SUPABASE_URL', 'SUPABASE_ANON_KEY', 'APP_EMAIL', 'APP_PASSWORD')
    foreach ($key in $keys) {
        $property = $config.PSObject.Properties[$key]
        if (-not $property -or [string]::IsNullOrWhiteSpace([string]$property.Value) -or
            [string]$property.Value -match 'your-project|your-client|replace-locally|example\.invalid') {
            throw "Lokale Konfiguration ausfuellen: $key (Werte werden nicht ausgegeben)."
        }
    }
}

function Restore-DopplerConfig {
    if (-not (Get-Command python.exe -ErrorAction SilentlyContinue)) {
        Install-Package 'Python.Python.3.13'
        Refresh-Path
    }
    & python.exe (Join-Path $repoRoot '.github\scripts\secret_distribution.py') local
    if ($LASTEXITCODE -ne 0) { throw 'Doppler-Import fehlgeschlagen. Python und doppler login pruefen.' }
}

function Assert-LocalConfig {
    $defines = Join-Path $frontend 'dart_defines.json'
    if (-not (Test-Path $defines)) { throw 'frontend/dart_defines.json fehlt; just setup ausfuehren.' }
    Assert-DartDefines -Json (Get-Content $defines -Raw -Encoding UTF8)
    if (-not (Test-Path (Join-Path $frontend 'android\app\google-services.json'))) {
        throw 'frontend/android/app/google-services.json fehlt; just setup ausfuehren.'
    }
}

try {
    if ($Action -eq 'setup') {
        Refresh-Path
        $doppler = Get-Command doppler.exe -ErrorAction SilentlyContinue
        if (-not $doppler) {
            Install-Package 'Doppler.doppler'
            $doppler = Get-Command doppler.exe -ErrorAction SilentlyContinue
        }
        if (-not $doppler) { throw 'Doppler CLI nach Installation nicht gefunden. Neues Terminal oeffnen und just setup wiederholen.' }
        Restore-DopplerConfig
        Assert-LocalConfig
        & (Join-Path $PSScriptRoot 'penpot\setup.ps1')
        if (-not (Get-Command git.exe -ErrorAction SilentlyContinue)) { Install-Package 'Git.Git' }
        $jdk = Find-Jdk
        if (-not $jdk) {
            Install-Package 'EclipseAdoptium.Temurin.17.JDK'
            $jdk = Find-Jdk
        }
        if (-not $jdk) { throw 'JDK 17 nicht gefunden. JAVA_HOME setzen und just setup wiederholen.' }

        $studio = Join-Path $env:ProgramFiles 'Android\Android Studio\bin\studio64.exe'
        $userStudio = Join-Path $env:LOCALAPPDATA 'Programs\Android Studio\bin\studio64.exe'
        if (-not (Test-Path $studio) -and -not (Test-Path $userStudio)) { Install-Package 'Google.AndroidStudio' }

        $flutter = Find-Flutter
        if (-not $flutter -or -not (Test-FlutterVersion $flutter)) {
            if (Test-Path $managedFlutter) {
                throw "Flutter-Verzeichnis unvollstaendig oder falsche Version: $managedFlutter. Bitte pruefen; es wird nicht ueberschrieben."
            }
            Invoke-Checked 'git.exe' @('clone', '--depth', '1', '--branch', $flutterVersion,
                'https://github.com/flutter/flutter.git', $managedFlutter)
            $flutter = Find-Flutter
        }
        if (-not (Test-FlutterVersion $flutter)) { throw "Flutter $flutterVersion erforderlich." }
        Write-Host "Flutter-SDK: $(Split-Path (Split-Path $flutter -Parent) -Parent)"
        Invoke-Checked $flutter @('config', '--jdk-dir', $jdk)
        Invoke-Checked $flutter @('precache', '--android')

        $sdk = Find-AndroidSdk
        $commandLineTools = Install-AndroidCommandLineTools $sdk
        $sdkManager = Join-Path $commandLineTools 'bin\sdkmanager.bat'
        $env:JAVA_HOME = $jdk
        $env:ANDROID_HOME = $sdk
        Invoke-Checked $flutter @('config', '--android-sdk', $sdk)
        # License acceptance stays interactive. No automatic 'yes' pipe.
        Invoke-Checked $sdkManager @("--sdk_root=$sdk", '--licenses')
        # Flutter 3.47.0 defaults + AGP 8.11.1 build tools. Gradle itself uses the wrapper.
        $sdkPackages = @('platform-tools', 'platforms;android-36',
            'build-tools;35.0.0', 'ndk;28.2.13676358', 'emulator', 'system-images;android-34;google_apis;x86_64')
        Invoke-Checked $sdkManager (@("--sdk_root=$sdk") + $sdkPackages)
        # sdkmanager can exit successfully after skipping packages with unaccepted licenses.
        $missingPackages = @($sdkPackages | Where-Object {
            $packageMetadata = Join-Path $sdk ($_.Replace(';', '\') + '\package.xml')
            -not (Test-Path -LiteralPath $packageMetadata -PathType Leaf)
        })
        if ($missingPackages.Count -gt 0) {
            throw "Android-SDK-Pakete fehlen: $($missingPackages -join ', '). Setup interaktiv ausfuehren und die Lizenzabfragen pruefen."
        }
        $emulator = Join-Path $sdk 'emulator\emulator.exe'
        $existingAvds = @(& $emulator -list-avds)
        if ($LASTEXITCODE -ne 0) { throw 'Vorhandene Android-Emulatoren konnten nicht ermittelt werden.' }
        if ($existingAvds -notcontains $avdName) {
            # 'no' declines a custom hardware profile; licenses above remain interactive.
            'no' | & (Join-Path $commandLineTools 'bin\avdmanager.bat') create avd --name $avdName `
                --package 'system-images;android-34;google_apis;x86_64' --device 'pixel_6'
            if ($LASTEXITCODE -ne 0) { throw 'Android-Emulator konnte nicht angelegt werden.' }
        }
    }

    $flutter = Find-Flutter
    if (-not $flutter) { throw 'Flutter fehlt. Zuerst just setup ausfuehren.' }
    if (-not (Test-FlutterVersion $flutter)) { throw "Flutter $flutterVersion erforderlich. just setup ausfuehren." }
    $dart = Join-Path (Split-Path $flutter -Parent) 'dart.bat'

    Push-Location $frontend
    try {
        switch ($Action) {
            'setup' {
                Invoke-Checked $flutter @('pub', 'get')
                Invoke-Checked $dart @('run', 'build_runner', 'build', '--delete-conflicting-outputs')
                Invoke-Checked $flutter @('doctor', '-v')
                Write-Host 'Projekt eingerichtet. Mit just devices ein Android-Geraet auswaehlen. Siehe README.md.'
            }
            'doctor' { Invoke-Checked $flutter @('doctor', '-v'); Assert-LocalConfig }
            'deps' { Invoke-Checked $flutter @('pub', 'get') }
            'codegen' { Invoke-Checked $dart @('run', 'build_runner', 'build', '--delete-conflicting-outputs') }
            'analyze' { Invoke-Checked $flutter @('analyze') }
            'test' { Invoke-Checked $flutter @('test') }
            'devices' { Invoke-Checked $flutter @('devices') }
            'emulator' { Invoke-Checked $flutter @('emulators', '--launch', $avdName) }
            { $_ -in 'run', 'acceptance' } {
                if (-not $Device) { throw 'Geraete-ID erforderlich: just devices, dann just run <id> bzw. just acceptance <id>.' }
                Assert-LocalConfig
                if ($Action -eq 'run') {
                    Invoke-Checked $flutter @('run', '-d', $Device, '--dart-define-from-file=dart_defines.json')
                } else {
                    Invoke-Checked $flutter @('test', 'integration_test/all_tests.dart', '--concurrency=1',
                        '-d', $Device, '--dart-define-from-file=dart_defines.json')
                }
            }
        }
    } finally { Pop-Location }
} catch {
    Write-Error $_.Exception.Message -ErrorAction Continue
    exit 1
}
