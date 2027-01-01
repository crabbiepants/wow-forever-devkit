#!/usr/bin/env bash
# Run an addon's wow-ui-sim client tests (WoW Forever profile, Interface 16001).
# Prefers the native WoW Sim Forever app (macOS/Linux) for zero VM overhead and
# falls back to Docker (ghcr.io/crabbiepants/wow-ui-sim-forever:<version>).
set -euo pipefail

WOW_UI_SIM_VERSION="0.1.44"
DOCKER_IMAGE="ghcr.io/crabbiepants/wow-ui-sim-forever:${WOW_UI_SIM_VERSION}"

usage() {
    cat <<EOF >&2
Usage:
  $0 [ADDON_DIR] [ADDON_NAME]

Options:
  WOW_SIM_BIN=/path/to/wow-sim   Override native binary path
  WOW_SIM_USE_DOCKER=1           Force Docker instead of native binary
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    usage
    exit 0
fi

if [[ $# -gt 2 ]]; then
    usage
    exit 2
fi

raw_dir="${1:-$PWD}"
if [[ ! -d "$raw_dir" ]]; then
    echo "Addon directory not found: $raw_dir" >&2
    exit 2
fi

addon_dir="$(cd "$raw_dir" && pwd -P)"
addon_name="${2:-$(basename "$addon_dir")}"
parent_dir="$(dirname "$addon_dir")"

find_native_bin() {
    if [[ "${WOW_SIM_USE_DOCKER:-0}" == "1" ]]; then
        return 1
    fi
    if [[ -n "${WOW_SIM_BIN:-}" && -x "$WOW_SIM_BIN" ]]; then
        printf '%s\n' "$WOW_SIM_BIN"
        return 0
    fi
    local candidate
    for candidate in \
        "/Applications/WoW Sim Forever.app/Contents/MacOS/wow-sim" \
        "$HOME/Applications/WoW Sim Forever.app/Contents/MacOS/wow-sim"; do
        if [[ -x "$candidate" ]]; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done
    if command -v wow-sim >/dev/null 2>&1; then
        command -v wow-sim
        return 0
    fi
    return 1
}

if wow_sim_bin="$(find_native_bin)"; then
    echo "Running $addon_name tests with native WoW Sim Forever: $wow_sim_bin"
    exec "$wow_sim_bin" \
        --no-saved-vars \
        --allow-ui-version-mismatch \
        --addons-path "$parent_dir" \
        run-tests "$addon_name"
fi

if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
    echo "Running $addon_name tests with Docker: $DOCKER_IMAGE"
    platform_args=()
    if [[ "$(uname -m)" == "arm64" || "$(uname -m)" == "aarch64" ]]; then
        platform_args=(--platform linux/amd64)
    fi
    exec docker run --rm "${platform_args[@]}" \
        -v "$addon_dir:/app/Interface/AddOns/$addon_name" \
        "$DOCKER_IMAGE" \
        run-tests "$addon_name"
fi

cat <<EOF >&2
Neither native WoW Sim Forever nor a running Docker daemon was found.
Install native WoW Sim Forever (recommended, zero Docker overhead):
  $(dirname "$0")/update-sim.sh
Or start Docker and re-run to use ${DOCKER_IMAGE}.
EOF
exit 1
