# Links wow-forever-devkit into Antigravity's global plugins folder using a Windows Junction
# (no admin required). Pass -SyncCopilot to also link skills into %USERPROFILE%\.copilot\skills.
param(
    [switch]$SyncCopilot
)
$ErrorActionPreference = "Stop"

$repo = (Resolve-Path (Split-Path $PSScriptRoot -Parent)).Path
$pluginsDir = Join-Path $env:USERPROFILE ".gemini\config\plugins"
$dst = Join-Path $pluginsDir "wow-addons"

New-Item -ItemType Directory -Path $pluginsDir -Force | Out-Null

if (Test-Path -LiteralPath $dst) {
    $item = Get-Item -LiteralPath $dst -Force
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        $target = ($item.Target | Select-Object -First 1)
        if ($target -and ((Resolve-Path $target -ErrorAction SilentlyContinue).Path -eq $repo)) {
            "Already linked: $dst -> $repo"
        } else {
            [IO.Directory]::Delete($dst)
            New-Item -ItemType Junction -Path $dst -Target $repo | Out-Null
            "Updated link: $dst -> $repo"
        }
    } else {
        throw "Refusing to overwrite non-junction directory: $dst. Move or remove it manually, then re-run."
    }
} else {
    New-Item -ItemType Junction -Path $dst -Target $repo | Out-Null
    "Linked: $dst -> $repo"
}

if ($SyncCopilot) {
    $copilotSkills = Join-Path $env:USERPROFILE ".copilot\skills"
    New-Item -ItemType Directory -Path $copilotSkills -Force | Out-Null
    foreach ($skillDir in (Get-ChildItem -LiteralPath (Join-Path $repo "skills") -Directory)) {
        $target = Join-Path $copilotSkills $skillDir.Name
        if (Test-Path -LiteralPath $target) {
            $item = Get-Item -LiteralPath $target -Force
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                $existing = ($item.Target | Select-Object -First 1)
                if ($existing -and ((Resolve-Path $existing -ErrorAction SilentlyContinue).Path -eq $skillDir.FullName)) {
                    "Copilot skill already linked: $($skillDir.Name)"
                    continue
                }
                [IO.Directory]::Delete($target)
            } else {
                if (Test-Path -LiteralPath (Join-Path $target ".git")) {
                    throw "Refusing to remove $target because it contains .git"
                }
                Remove-Item -LiteralPath $target -Recurse -Force
            }
        }
        New-Item -ItemType Junction -Path $target -Target $skillDir.FullName | Out-Null
        "Linked Copilot skill: $target -> $($skillDir.FullName)"
    }
}
