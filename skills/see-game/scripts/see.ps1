# Takes a picture of the WoW window, and nothing else on the screen. It only looks: no clicks or keys go to the game.
param(
    [int[]]$Crop, # left, top, width, height: only this part, at full size
    [int]$Wait = 0, # seconds first, so you can point at something
    [string]$Out = (Join-Path $env:TEMP "wow-see.png")
)
$ErrorActionPreference = "Stop"
$game = Get-Process Wow* | Where-Object { $_.MainWindowTitle -eq "World of Warcraft" } | Select-Object -First 1
if (-not $game) { throw "WoW isn't running." }

Add-Type -AssemblyName System.Drawing
if (-not ("WowSee.Win" -as [type])) {
    Add-Type -Namespace WowSee -Name Win -MemberDefinition @"
[StructLayout(LayoutKind.Sequential)] public struct Rect { public int Left, Top, Right, Bottom; }
[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
[DllImport("user32.dll")] public static extern bool IsIconic(IntPtr window);
[DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr window, out Rect rect);
[DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr window, IntPtr dc, uint flags);
"@
}
[void][WowSee.Win]::SetProcessDPIAware()
$window = $game.MainWindowHandle
if ($Wait) { Start-Sleep $Wait }
if ([WowSee.Win]::IsIconic($window)) { throw "WoW is minimized, so there's nothing to see." }

$rect = New-Object WowSee.Win+Rect
[void][WowSee.Win]::GetClientRect($window, [ref]$rect)
$picture = New-Object Drawing.Bitmap $rect.Right, $rect.Bottom
$canvas = [Drawing.Graphics]::FromImage($picture)
$dc = $canvas.GetHdc()
$worked = [WowSee.Win]::PrintWindow($window, $dc, 3) # 3: just the inside of the window, even if something covers it
$canvas.ReleaseHdc($dc)
if ($worked -and $Crop) {
    $part = $picture.Clone((New-Object Drawing.Rectangle $Crop), $picture.PixelFormat)
    $part.Save($Out)
    $part.Dispose()
} elseif ($worked) { $picture.Save($Out) }
$canvas.Dispose()
$picture.Dispose()
if (-not $worked) { throw "Windows couldn't take the picture." }
"$Out (the whole window is $($rect.Right)x$($rect.Bottom))"
