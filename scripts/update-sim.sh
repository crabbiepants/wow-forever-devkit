#!/usr/bin/env bash
# Install/update the native WoW Sim Forever app (macOS Apple Silicon), or bump
# the pinned upstream Osso/wow-ui-sim version across wow-forever-devkit.
set -euo pipefail

WOW_UI_SIM_VERSION="0.1.44"
UPSTREAM_REPO="Osso/wow-ui-sim"

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
devkit_root="$(cd "$script_dir/.." && pwd -P)"

usage() {
    cat <<EOF >&2
Usage:
  $0 [--user] [--force]     Install or update local native WoW Sim Forever to v${WOW_UI_SIM_VERSION}
  $0 --bump [VERSION]       Bump pinned upstream Osso/wow-ui-sim version across devkit files

Options:
  --user                    Install into ~/Applications instead of /Applications
  --force                   Reinstall even if already at the pinned version
EOF
}

mode="install"
bump_ver=""
install_base="/Applications"
force=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        --user)
            install_base="$HOME/Applications"
            shift
            ;;
        --force)
            force=1
            shift
            ;;
        --bump)
            mode="bump"
            if [[ $# -ge 2 && "${2:-}" != --* ]]; then
                bump_ver="${2#v}"
                shift 2
            else
                shift
            fi
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Unknown argument: $1" >&2
            usage
            exit 2
            ;;
    esac
done

bump_version() {
    if ! command -v gh >/dev/null 2>&1; then
        echo "gh CLI is required for --bump." >&2
        exit 1
    fi

    local target="$bump_ver"
    if [[ -z "$target" ]]; then
        local tag
        tag="$(gh release view -R "$UPSTREAM_REPO" --json tagName --jq '.tagName')"
        target="${tag#v}"
    fi
    if [[ ! "$target" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        echo "Invalid semantic version: '$target'" >&2
        exit 1
    fi

    echo "Checking $UPSTREAM_REPO release v${target} Forever assets..."
    local assets
    assets="$(gh release view "v${target}" -R "$UPSTREAM_REPO" --json assets --jq '.assets[].name')"
    local required
    for required in \
        "wow-ui-sim-v${target}-forever-linux-x86_64.tar.gz" \
        "wow-ui-sim-v${target}-forever-macos-aarch64.dmg" \
        "wow-ui-sim-v${target}-forever-windows-x86_64.zip"; do
        if ! grep -qxF "$required" <<<"$assets"; then
            echo "Release v${target} is missing expected asset: $required" >&2
            exit 1
        fi
    done

    local old="$WOW_UI_SIM_VERSION"
    if [[ "$old" == "$target" ]]; then
        echo "Already pinned to v${target}."
        exit 0
    fi

    echo "Bumping pinned wow-ui-sim version: $old -> $target"
    python3 - "$devkit_root" "$old" "$target" <<'PY'
import pathlib, sys

root = pathlib.Path(sys.argv[1])
old, new = sys.argv[2], sys.argv[3]
replacements = [
    ("docker/Dockerfile.forever", f"ARG WOW_UI_SIM_VERSION={old}", f"ARG WOW_UI_SIM_VERSION={new}"),
    (".github/workflows/wow-ui-sim.yml", f"wow-ui-sim-forever:{old}", f"wow-ui-sim-forever:{new}"),
    ("scripts/run-sim.sh", f'WOW_UI_SIM_VERSION="{old}"', f'WOW_UI_SIM_VERSION="{new}"'),
    ("scripts/run-sim.ps1", f'$WowUiSimVersion = "{old}"', f'$WowUiSimVersion = "{new}"'),
    ("scripts/update-sim.sh", f'WOW_UI_SIM_VERSION="{old}"', f'WOW_UI_SIM_VERSION="{new}"'),
    ("scripts/update-sim.ps1", f'$WowUiSimVersion = "{old}"', f'$WowUiSimVersion = "{new}"'),
    ("README.md", f"wow-ui-sim-forever:{old}", f"wow-ui-sim-forever:{new}"),
    ("skills/bootstrap-addon/references/testing-and-setup.md", f"wow-ui-sim-forever:{old}", f"wow-ui-sim-forever:{new}"),
    ("skills/bootstrap-addon/references/testing-and-setup.md", f"v{old}", f"v{new}"),
]
for rel, src, dst in replacements:
    path = root / rel
    text = path.read_text(encoding="utf-8")
    if src not in text:
        sys.exit(f"Expected string not found in {rel}: {src}")
    path.write_text(text.replace(src, dst), encoding="utf-8")
PY

    "$devkit_root/scripts/test-self.sh"
    cat <<EOF

Bumped wow-forever-devkit to wow-ui-sim v${target}.
Next steps:
  1. Commit and push to main so build-forever-image.yml publishes ghcr.io/crabbiepants/wow-ui-sim-forever:${target}.
  2. Run ./scripts/update-sim.sh locally to update your native WoW Sim Forever app.
EOF
}

if [[ "$mode" == "bump" ]]; then
    bump_version
    exit 0
fi

if [[ "$(uname -s)" != "Darwin" || "$(uname -m)" != "arm64" ]]; then
    echo "Automated native install currently supports macOS Apple Silicon (arm64)." >&2
    echo "On Windows 11, run scripts/update-sim.ps1. On Linux, use Docker via scripts/run-sim.sh." >&2
    exit 1
fi

app_dest="$install_base/WoW Sim Forever.app"
bin_path="$app_dest/Contents/MacOS/wow-sim"

if [[ "$force" -eq 0 && -x "$bin_path" ]]; then
    installed_ver="$("$bin_path" --version 2>/dev/null | awk '{print $2}' || true)"
    if [[ "$installed_ver" == "$WOW_UI_SIM_VERSION" ]]; then
        echo "WoW Sim Forever is already up to date (v${installed_ver}) at $app_dest."
        exit 0
    fi
    echo "Updating WoW Sim Forever: ${installed_ver:-unknown} -> ${WOW_UI_SIM_VERSION}"
fi

tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/wow-sim-update.XXXXXX")"
mount_dir="$tmp_dir/mount"
dmg_name="wow-ui-sim-v${WOW_UI_SIM_VERSION}-forever-macos-aarch64.dmg"
dmg_path="$tmp_dir/$dmg_name"
mounted=0

cleanup() {
    if [[ "$mounted" -eq 1 ]]; then
        hdiutil detach "$mount_dir" -quiet >/dev/null 2>&1 || true
    fi
    rm -rf "$tmp_dir"
}
trap cleanup EXIT

echo "Downloading $dmg_name from $UPSTREAM_REPO..."
if command -v gh >/dev/null 2>&1; then
    gh release download "v${WOW_UI_SIM_VERSION}" -R "$UPSTREAM_REPO" -p "$dmg_name" -D "$tmp_dir" --clobber
else
    curl -fsSL "https://github.com/${UPSTREAM_REPO}/releases/download/v${WOW_UI_SIM_VERSION}/${dmg_name}" -o "$dmg_path"
fi

mkdir -p "$mount_dir" "$install_base"
echo "Mounting DMG..."
hdiutil attach "$dmg_path" -nobrowse -readonly -mountpoint "$mount_dir" -quiet
mounted=1

if [[ ! -d "$mount_dir/WoW Sim Forever.app" ]]; then
    echo "WoW Sim Forever.app not found inside $dmg_name" >&2
    exit 1
fi

echo "Installing to $app_dest..."
rm -rf "$app_dest"
ditto "$mount_dir/WoW Sim Forever.app" "$app_dest"

hdiutil detach "$mount_dir" -quiet >/dev/null 2>&1 || true
mounted=0

xattr -dr com.apple.quarantine "$app_dest" >/dev/null 2>&1 || true
installed_out="$("$bin_path" --version | tail -n 1)"
echo "Installed: $installed_out at $app_dest"
