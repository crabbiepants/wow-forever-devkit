#!/usr/bin/env bash
# Links this repo into WoW Forever's AddOns folder on macOS so git pull + /reload is all you need.
set -euo pipefail

game="/Applications/World of Warcraft/_forever_"
while [ $# -gt 0 ]; do
    case "$1" in
        --game) game="${2:?missing value for --game}"; shift 2 ;;
        -h|--help)
            echo "Usage: ./tools/link.sh [--game \"/path/to/World of Warcraft/_forever_\"]"
            exit 0
            ;;
        *) game="$1"; shift ;;
    esac
done

addons="$game/Interface/AddOns"
if [ ! -d "$addons" ]; then
    echo "Can't find $addons. Pass --game to say where WoW Forever is installed." >&2
    exit 1
fi

repo="$(cd "$(dirname "$0")/.." && pwd -P)"
dst="$addons/__ADDON_NAME__"

if [ -L "$dst" ]; then
    current="$(cd "$dst" 2>/dev/null && pwd -P || true)"
    if [ "$current" = "$repo" ]; then
        echo "Already linked: $dst -> $repo"
        exit 0
    fi
    rm "$dst"
elif [ -e "$dst" ]; then
    if [ -e "$dst/.git" ]; then
        echo "Refusing to remove $dst because it contains a .git folder." >&2
        exit 1
    fi
    rm -rf "$dst"
fi

ln -s "$repo" "$dst"
echo "Linked $dst -> $repo"
echo "Remove or ignore __ADDON_NAME__ in the CurseForge app on this machine so it won't overwrite your repo."
echo "Restart WoW if it was already running; after that, git pull + /reload picks up Lua changes."
