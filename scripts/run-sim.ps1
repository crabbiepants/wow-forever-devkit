# Run an addon's wow-ui-sim client tests (WoW Forever profile, Interface 16001).
# Prefers native wow-sim.exe (Windows 11) and falls back to Docker.
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$AddonDir = (Get-Location).Path,

    [Parameter(Position = 1)]
    [string]$AddonName = "",

    [switch]$UseDocker
)

$ErrorActionPreference = "Stop"

$WowUiSimVersion = "0.1.44"
$DockerImage = "ghcr.io/crabbiepants/wow-ui-sim-forever:$WowUiSimVersion"

if (-not (Test-Path -LiteralPath $AddonDir -PathType Container)) {
    throw "Addon directory not found: $AddonDir"
}

$resolvedDir = (Resolve-Path -LiteralPath $AddonDir).Path
if ([string]::IsNullOrWhiteSpace($AddonName)) {
    $AddonName = Split-Path -Path $resolvedDir -Leaf
}
$parentDir = Split-Path -Path $resolvedDir -Parent

function Find-NativeWowSim {
    if ($UseDocker -or $env:WOW_SIM_USE_DOCKER -eq "1") {
        return $null
    }
    if ($env:WOW_SIM_BIN -and (Test-Path -LiteralPath $env:WOW_SIM_BIN -PathType Leaf)) {
        return $env:WOW_SIM_BIN
    }
    $candidates = @(
        (Join-Path $env:LOCALAPPDATA "Programs\WoW Sim Forever\wow-sim.exe"),
        (Join-Path $env:ProgramFiles "WoW Sim Forever\wow-sim.exe")
    )
    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) {
            return $candidate
        }
    }
    $cmd = Get-Command wow-sim.exe -ErrorAction SilentlyContinue
    if ($cmd) {
        return $cmd.Source
    }
    return $null
}

$nativeBin = Find-NativeWowSim
if ($nativeBin) {
    Write-Host "Running $AddonName tests with native WoW Sim Forever: $nativeBin"
    & $nativeBin --no-saved-vars --allow-ui-version-mismatch --addons-path $parentDir run-tests $AddonName
    exit $LASTEXITCODE
}

$dockerCmd = Get-Command docker -ErrorAction SilentlyContinue
if ($dockerCmd) {
    docker info *> $null
    if ($LASTEXITCODE -eq 0) {
        Write-Host "Running $AddonName tests with Docker: $DockerImage"
        docker run --rm -v "${resolvedDir}:/app/Interface/AddOns/$AddonName" $DockerImage run-tests $AddonName
        exit $LASTEXITCODE
    }
}

$updateScript = Join-Path $PSScriptRoot "update-sim.ps1"
Write-Error @"
Neither native WoW Sim Forever nor a running Docker daemon was found.
Install native WoW Sim Forever (recommended, zero Docker overhead):
  $updateScript
Or start Docker Desktop and re-run to use $DockerImage.
"@
exit 1
