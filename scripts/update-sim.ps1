# Install/update native WoW Sim Forever on Windows 11, or bump the pinned
# upstream Osso/wow-ui-sim version across wow-forever-devkit.
[CmdletBinding()]
param(
    [switch]$Installer,
    [switch]$Force,
    [switch]$Bump,
    [Parameter(Position = 0)]
    [string]$Version = ""
)

$ErrorActionPreference = "Stop"

$WowUiSimVersion = "0.1.44"
$UpstreamRepo = "Osso/wow-ui-sim"
$DevkitRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

if ($Bump) {
    if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
        throw "gh CLI is required for -Bump."
    }

    $target = $Version.TrimStart("v")
    if ([string]::IsNullOrWhiteSpace($target)) {
        $tag = gh release view -R $UpstreamRepo --json tagName --jq ".tagName"
        $target = $tag.Trim().TrimStart("v")
    }
    if ($target -notmatch '^\d+\.\d+\.\d+$') {
        throw "Invalid semantic version: '$target'"
    }

    Write-Host "Checking $UpstreamRepo release v$target Forever assets..."
    $assets = gh release view "v$target" -R $UpstreamRepo --json assets --jq ".assets[].name"
    $required = @(
        "wow-ui-sim-v$target-forever-linux-x86_64.tar.gz",
        "wow-ui-sim-v$target-forever-macos-aarch64.dmg",
        "wow-ui-sim-v$target-forever-windows-x86_64.zip"
    )
    foreach ($req in $required) {
        if ($assets -notcontains $req) {
            throw "Release v$target is missing expected asset: $req"
        }
    }

    $old = $WowUiSimVersion
    if ($old -eq $target) {
        Write-Host "Already pinned to v$target."
        exit 0
    }

    Write-Host "Bumping pinned wow-ui-sim version: $old -> $target"
    $replacements = @(
        @{ Path = "docker/Dockerfile.forever"; Old = "ARG WOW_UI_SIM_VERSION=$old"; New = "ARG WOW_UI_SIM_VERSION=$target" },
        @{ Path = ".github/workflows/wow-ui-sim.yml"; Old = "wow-ui-sim-forever:$old"; New = "wow-ui-sim-forever:$target" },
        @{ Path = "scripts/run-sim.sh"; Old = "WOW_UI_SIM_VERSION=`"$old`""; New = "WOW_UI_SIM_VERSION=`"$target`"" },
        @{ Path = "scripts/run-sim.ps1"; Old = "`$WowUiSimVersion = `"$old`""; New = "`$WowUiSimVersion = `"$target`"" },
        @{ Path = "scripts/update-sim.sh"; Old = "WOW_UI_SIM_VERSION=`"$old`""; New = "WOW_UI_SIM_VERSION=`"$target`"" },
        @{ Path = "scripts/update-sim.ps1"; Old = "`$WowUiSimVersion = `"$old`""; New = "`$WowUiSimVersion = `"$target`"" },
        @{ Path = "README.md"; Old = "wow-ui-sim-forever:$old"; New = "wow-ui-sim-forever:$target" },
        @{ Path = "skills/bootstrap-addon/references/testing-and-setup.md"; Old = "wow-ui-sim-forever:$old"; New = "wow-ui-sim-forever:$target" },
        @{ Path = "skills/bootstrap-addon/references/testing-and-setup.md"; Old = "v$old"; New = "v$target" }
    )
    foreach ($item in $replacements) {
        $fullPath = Join-Path $DevkitRoot $item.Path
        $content = [System.IO.File]::ReadAllText($fullPath)
        if (-not $content.Contains($item.Old)) {
            throw "Expected string not found in $($item.Path): $($item.Old)"
        }
        $updated = $content.Replace($item.Old, $item.New)
        [System.IO.File]::WriteAllText($fullPath, $updated, [System.Text.UTF8Encoding]::new($false))
    }

    Write-Host "Bumped wow-forever-devkit to wow-ui-sim v$target."
    Write-Host "Next: run ./scripts/test-self.sh (Git Bash/WSL), commit and push to main so build-forever-image.yml publishes ghcr.io/crabbiepants/wow-ui-sim-forever:$target, then run .\scripts\update-sim.ps1."
    exit 0
}

$installDir = Join-Path $env:LOCALAPPDATA "Programs\WoW Sim Forever"
$exePath = Join-Path $installDir "wow-sim.exe"

if (-not $Force -and -not $Installer -and (Test-Path -LiteralPath $exePath -PathType Leaf)) {
    $out = (& $exePath --version 2>$null | Select-Object -Last 1)
    if ($out -match '(\d+\.\d+\.\d+)' -and $Matches[1] -eq $WowUiSimVersion) {
        Write-Host "WoW Sim Forever is already up to date (v$WowUiSimVersion) at $installDir."
        exit 0
    }
    Write-Host "Updating WoW Sim Forever to v$WowUiSimVersion..."
}

$tmpDir = Join-Path $env:TEMP ("wow-sim-update-" + [Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Force -Path $tmpDir | Out-Null

try {
    if ($Installer) {
        $assetName = "wow-ui-sim-v$WowUiSimVersion-forever-windows-x86_64-setup.exe"
    } else {
        $assetName = "wow-ui-sim-v$WowUiSimVersion-forever-windows-x86_64.zip"
    }
    $assetPath = Join-Path $tmpDir $assetName

    Write-Host "Downloading $assetName from $UpstreamRepo..."
    if (Get-Command gh -ErrorAction SilentlyContinue) {
        gh release download "v$WowUiSimVersion" -R $UpstreamRepo -p $assetName -D $tmpDir --clobber
    } else {
        $url = "https://github.com/$UpstreamRepo/releases/download/v$WowUiSimVersion/$assetName"
        Invoke-WebRequest -Uri $url -OutFile $assetPath
    }

    if ($Installer) {
        Write-Host "Launching installer $assetName..."
        Start-Process -FilePath $assetPath -Wait
        exit 0
    }

    $extractDir = Join-Path $tmpDir "extract"
    Expand-Archive -LiteralPath $assetPath -DestinationPath $extractDir -Force
    $nested = Get-ChildItem -LiteralPath $extractDir -Directory | Select-Object -First 1
    if (-not $nested) {
        throw "Unexpected archive layout in $assetName"
    }

    if (Test-Path -LiteralPath $installDir) {
        Remove-Item -LiteralPath $installDir -Recurse -Force
    }
    New-Item -ItemType Directory -Force -Path (Split-Path -Path $installDir -Parent) | Out-Null
    Move-Item -LiteralPath $nested.FullName -Destination $installDir

    $verOut = (& $exePath --version | Select-Object -Last 1)
    Write-Host "Installed: $verOut at $installDir"
} finally {
    if (Test-Path -LiteralPath $tmpDir) {
        Remove-Item -LiteralPath $tmpDir -Recurse -Force
    }
}
