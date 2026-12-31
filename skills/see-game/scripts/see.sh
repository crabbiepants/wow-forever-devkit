#!/usr/bin/env bash
# Takes a picture of the WoW window on macOS, and nothing else on the screen.
# It only looks: no clicks or keys go to the game.
# Requires Screen Recording permission for the app running this script.
set -euo pipefail

crop=""
wait_secs=0
out="${TMPDIR:-/tmp}/wow-see.png"

while [ $# -gt 0 ]; do
    case "$1" in
        --crop) crop="${2:?missing value for --crop}"; shift 2 ;;
        --wait) wait_secs="${2:?missing value for --wait}"; shift 2 ;;
        --out)  out="${2:?missing value for --out}"; shift 2 ;;
        *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
done

if [ "$wait_secs" -gt 0 ] 2>/dev/null; then
    sleep "$wait_secs"
fi

# Find the largest on-screen window owned by World of Warcraft.
win_info=$(swift -e '
import CoreGraphics
import Foundation
let opts: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
let list = (CGWindowListCopyWindowInfo(opts, kCGNullWindowID) as? [[String: Any]]) ?? []
var best: (id: Int, w: Int, h: Int)?
for w in list {
    let owner = (w[kCGWindowOwnerName as String] as? String) ?? ""
    guard owner == "World of Warcraft" || owner.hasPrefix("Wow") else { continue }
    let layer = (w[kCGWindowLayer as String] as? Int) ?? -1
    guard layer == 0 else { continue }
    guard let bounds = w[kCGWindowBounds as String] as? [String: Any],
          let id = w[kCGWindowNumber as String] as? Int,
          let width = bounds["Width"] as? Double,
          let height = bounds["Height"] as? Double,
          width > 100, height > 100 else { continue }
    let area = Int(width * height)
    if best == nil || area > best!.w * best!.h {
        best = (id, Int(width), Int(height))
    }
}
if let b = best {
    print("\(b.id) \(b.w) \(b.h)")
}
')

if [ -z "$win_info" ]; then
    echo "WoW isn't running or has no visible window." >&2
    exit 1
fi

read -r win_id win_w win_h <<< "$win_info"
screencapture -x -o -l "$win_id" "$out"

if [ -n "$crop" ]; then
    IFS=',' read -r cx cy cw ch <<< "$crop"
    sips --cropOffset "$cy" "$cx" --cropToHeightWidth "$ch" "$cw" "$out" >/dev/null
fi

dims=$(sips -g pixelWidth -g pixelHeight "$out" | awk '/pixelWidth/{w=$2}/pixelHeight/{h=$2}END{print w"x"h}')
echo "$out (captured $dims, window ${win_w}x${win_h})"
