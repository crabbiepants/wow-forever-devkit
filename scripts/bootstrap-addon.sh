#!/usr/bin/env bash

set -euo pipefail

usage() {
    echo "Usage: $0 [--new] [--no-git-config] TARGET_ADDON_DIRECTORY ADDON_NAME" >&2
}

new_addon=0
configure_git=1
positional=()

while [[ $# -gt 0 ]]; do
    case "$1" in
        --new)
            new_addon=1
            shift
            ;;
        --no-git-config)
            configure_git=0
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        -*)
            echo "Unknown option: $1" >&2
            usage
            exit 2
            ;;
        *)
            positional+=("$1")
            shift
            ;;
    esac
done

if [[ ${#positional[@]} -ne 2 ]]; then
    usage
    exit 2
fi

raw_target="${positional[0]%/}"
addon="${positional[1]}"

if [[ ! "$addon" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
    echo "Invalid addon name '$addon'; use letters, digits, and underscores without a leading digit." >&2
    exit 2
fi

if (( new_addon == 1 )) && [[ ! -e "$raw_target" ]]; then
    mkdir -p "$raw_target"
fi

if [[ ! -d "$raw_target" ]]; then
    echo "Target is not a directory: $raw_target (pass --new to create it)" >&2
    exit 2
fi

target="$(cd "$raw_target" && pwd -P)"

if [[ "${target##*/}" == "OneMoreQuest" || "$addon" == "OneMoreQuest" ]]; then
    echo "OneMoreQuest is explicitly exempt: its AddonTest integration retains AddonSim." >&2
    echo "Do not apply the canonical wow-ui-sim template migration to this addon." >&2
    exit 2
fi

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
template_dir="$(cd "$script_dir/../template" && pwd -P)"
copied=0
skipped=0

if (( new_addon == 1 )) && [[ ! -e "$target/.git" ]]; then
    git -C "$target" init -b main >/dev/null
    echo "Initialized Git repository on branch main."
fi

render_template() {
    local source_file="$1"
    local relative_dest="$2"
    local destination="$target/$relative_dest"

    if [[ -e "$destination" || -L "$destination" ]]; then
        echo "Skipped existing file: $relative_dest"
        skipped=$((skipped + 1))
        return 0
    fi

    mkdir -p "$(dirname "$destination")"
    local temporary_file
    temporary_file="$(mktemp "${TMPDIR:-/tmp}/wow-forever-devkit.XXXXXX")"
    sed "s/__ADDON_NAME__/$addon/g" "$source_file" > "$temporary_file"
    cp "$temporary_file" "$destination"
    rm -f "$temporary_file"
    if [[ -x "$source_file" ]]; then
        chmod +x "$destination"
    fi
    echo "Created: $relative_dest"
    copied=$((copied + 1))
}

canonical_files=(
    "AGENTS.md"
    "CLAUDE.md"
    ".gitattributes"
    ".github/copilot-instructions.md"
    ".github/workflows/wow-ui-sim.yml"
    "tests/load.lua"
    "tools/link.sh"
    "tools/link.ps1"
)

for relative_path in "${canonical_files[@]}"; do
    render_template "$template_dir/$relative_path" "$relative_path"
done

# Only add .githooks if the repo does not already keep hooks under tools/hooks.
if [[ ! -d "$target/tools/hooks" ]]; then
    render_template "$template_dir/.githooks/pre-commit" ".githooks/pre-commit"
    render_template "$template_dir/.githooks/pre-push" ".githooks/pre-push"
fi

if (( new_addon == 1 )); then
    render_template "$template_dir/new-addon/.gitignore" ".gitignore"
    render_template "$template_dir/new-addon/.pkgmeta" ".pkgmeta"
    render_template "$template_dir/new-addon/__ADDON_NAME__.toc" "$addon.toc"
    render_template "$template_dir/new-addon/__ADDON_NAME__.lua" "$addon.lua"
fi

if (( configure_git == 1 )) && [[ -e "$target/.git" ]]; then
    git -C "$target" config user.name "crabbiepants"
    git -C "$target" config user.email "16806432+crabbiepants@users.noreply.github.com"
    git -C "$target" config pull.rebase true
    git -C "$target" config merge.ff only
    if [[ -d "$target/tools/hooks" ]]; then
        git -C "$target" config core.hooksPath "tools/hooks"
    elif [[ -d "$target/.githooks" ]]; then
        git -C "$target" config core.hooksPath ".githooks"
    fi
    echo "Configured local git identity, pull/merge settings, and core.hooksPath."
fi

echo "Bootstrap complete: created $copied file(s), skipped $skipped existing file(s)."
if (( skipped > 0 )); then
    echo "Existing files were not changed; review them against the canonical template." >&2
fi

"$script_dir/audit-addon.sh" "$target"
