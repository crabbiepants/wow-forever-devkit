#!/usr/bin/env bash
# Links wow-forever-devkit into Antigravity's global plugins folder on macOS.
# Pass --sync-copilot to also symlink bundled skills into ~/.copilot/skills/.
set -euo pipefail

sync_copilot=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --sync-copilot)
            sync_copilot=1
            shift
            ;;
        -h|--help)
            echo "Usage: ./scripts/install-plugin.sh [--sync-copilot]"
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
            exit 2
            ;;
    esac
done

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
plugins_dir="$HOME/.gemini/config/plugins"
dst="$plugins_dir/wow-addons"

mkdir -p "$plugins_dir"

if [[ -L "$dst" ]]; then
    current="$(cd "$dst" 2>/dev/null && pwd -P || true)"
    if [[ "$current" == "$repo" ]]; then
        echo "Already linked: $dst -> $repo"
    else
        rm "$dst"
        ln -s "$repo" "$dst"
        echo "Updated link: $dst -> $repo"
    fi
elif [[ -e "$dst" ]]; then
    echo "Refusing to overwrite non-symlink directory: $dst" >&2
    echo "Move or delete it manually, then re-run this script." >&2
    exit 1
else
    ln -s "$repo" "$dst"
    echo "Linked: $dst -> $repo"
fi

if (( sync_copilot == 1 )); then
    copilot_skills="$HOME/.copilot/skills"
    mkdir -p "$copilot_skills"
    for skill_dir in "$repo"/skills/*; do
        [[ -d "$skill_dir" ]] || continue
        skill_name="$(basename "$skill_dir")"
        target="$copilot_skills/$skill_name"
        if [[ -L "$target" ]]; then
            cur="$(cd "$target" 2>/dev/null && pwd -P || true)"
            if [[ "$cur" == "$skill_dir" ]]; then
                echo "Copilot skill already linked: $skill_name"
                continue
            fi
            rm "$target"
        elif [[ -e "$target" ]]; then
            if [[ -e "$target/.git" ]]; then
                echo "Refusing to remove $target because it contains .git" >&2
                exit 1
            fi
            rm -rf "$target"
        fi
        ln -s "$skill_dir" "$target"
        echo "Linked Copilot skill: $target -> $skill_dir"
    done
fi
