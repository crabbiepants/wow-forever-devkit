#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
devkit_root="$(cd "$script_dir/.." && pwd -P)"

usage() {
    cat <<EOF >&2
Usage:
  $0 TARGET_ADDON_DIRECTORY
  $0 --all [BASE_DIRECTORY]
EOF
}

if [[ $# -lt 1 || $# -gt 2 ]]; then
    usage
    exit 2
fi

audit_single() {
    local raw_target="$1"
    if [[ ! -d "$raw_target" ]]; then
        echo "Target is not a directory: $raw_target" >&2
        return 2
    fi

    local target
    target="$(cd "$raw_target" && pwd -P)"
    local errors=0
    local addon_directory="${target##*/}"

    if [[ "$addon_directory" == "OneMoreQuest" ||
        -f "$target/OneMoreQuest.toc" ||
        -f "$target/addons/OneMoreQuest/OneMoreQuest.toc" ]]; then
        if [[ -f "$target/AGENTS.md" ]] &&
            grep -qF 'wow-addons-plugin' "$target/AGENTS.md"; then
            echo "Stale wow-addons-plugin reference in AGENTS.md (update to wow-forever-devkit)." >&2
            return 1
        fi
        echo "Named policy exception applied: OneMoreQuest retains AddonSim for its AddonTest integration."
        echo "The canonical wow-ui-sim template requirements and obsolete-reference checks were not applied."
        echo "Audit passed with the explicit OneMoreQuest exception: $target"
        return 0
    fi

    local required_files=(
        "AGENTS.md"
        "CLAUDE.md"
        ".github/copilot-instructions.md"
        ".github/workflows/wow-ui-sim.yml"
        "tests/load.lua"
        "tools/link.sh"
        "tools/link.ps1"
    )

    local relative_path
    for relative_path in "${required_files[@]}"; do
        if [[ ! -f "$target/$relative_path" ]]; then
            echo "Missing canonical file: $relative_path" >&2
            errors=1
        fi
    done

    if [[ -f "$target/AGENTS.md" ]] &&
        ! grep -qi 'crabbiepants/wow-forever-devkit/rules/AGENTS\.md' "$target/AGENTS.md"; then
        echo "AGENTS.md does not reference crabbiepants/wow-forever-devkit/rules/AGENTS.md." >&2
        errors=1
    fi

    if [[ -f "$target/.github/workflows/wow-ui-sim.yml" ]]; then
        local workflow="$target/.github/workflows/wow-ui-sim.yml"
        if ! grep -Eq 'crabbiepants/wow-forever-devkit/\.github/workflows/wow-ui-sim\.yml@' "$workflow"; then
            echo ".github/workflows/wow-ui-sim.yml does not call crabbiepants/wow-forever-devkit/.github/workflows/wow-ui-sim.yml." >&2
            errors=1
        fi
    fi

    if [[ -f "$target/.pkgmeta" ]]; then
        local doc_file
        for doc_file in AGENTS.md CLAUDE.md; do
            if [[ -f "$target/$doc_file" ]] &&
                ! grep -Eq "^[[:space:]]*-[[:space:]]*${doc_file}([[:space:]]|$)" "$target/.pkgmeta"; then
                echo ".pkgmeta does not ignore $doc_file." >&2
                errors=1
            fi
        done
    fi

    local path
    while IFS= read -r path; do
        echo "Stale wow-addons-plugin reference: ${path#"$target"/}" >&2
        errors=1
    done < <(
        find "$target" \
            \( -type d \( -name .git -o -name node_modules \) -prune \) -o \
            -type f -exec grep -IlF -- 'wow-addons-plugin' {} +
    )

    while IFS= read -r path; do
        echo "Prohibited obsolete file: ${path#"$target"/}" >&2
        errors=1
    done < <(
        find "$target" \
            \( -type d \( -name .git -o -name node_modules \) -prune \) -o \
            \( -type f -name 'addonsim.config.ts' -print \)
    )

    while IFS= read -r path; do
        echo "Prohibited obsolete directory: ${path#"$target"/}" >&2
        errors=1
    done < <(
        find "$target" \
            \( -type d \( -name .git -o -name node_modules \) -prune \) -o \
            \( -type d -path '*/sim/scenarios' -print \)
    )

    local references
    while IFS= read -r path; do
        references="$(grep -IniE -- 'addonsim|wow-client-sim' "$path" || true)"
        references="$(
            printf '%s\n' "$references" |
                grep -Eiv \
                    -e 'OneMoreQuest.*(AddonSim|wow-client-sim)|(AddonSim|wow-client-sim).*OneMoreQuest' \
                    -e '(AddonSim|wow-client-sim).*(retired|must not|do not|removed|obsolete)' \
                    -e '(retired|must not|do not|removed|obsolete).*(AddonSim|wow-client-sim)' ||
                true
        )"
        if [[ -n "$references" ]]; then
            echo "Prohibited obsolete reference: ${path#"$target"/}" >&2
            printf '%s\n' "$references" >&2
            errors=1
        fi
    done < <(
        find "$target" \
            \( -type d \( -name .git -o -name node_modules \) -prune \) -o \
            -type f -exec grep -IilE -- 'addonsim|wow-client-sim' {} +
    )

    while IFS= read -r path; do
        echo "Unresolved addon placeholder: ${path#"$target"/}" >&2
        errors=1
    done < <(
        find "$target" \
            \( -type d \( -name .git -o -name node_modules \) -prune \) -o \
            -type f -exec grep -IlF -- '__ADDON_NAME__' {} +
    )

    if (( errors != 0 )); then
        echo "Audit failed: $target" >&2
        return 1
    fi

    echo "Audit passed: $target"
    return 0
}

if [[ "$1" == "--all" ]]; then
    base_dir="${2:-$(cd "$devkit_root/.." && pwd -P)}"
    if [[ ! -d "$base_dir" ]]; then
        echo "Base directory is not a directory: $base_dir" >&2
        exit 2
    fi
    base_dir="$(cd "$base_dir" && pwd -P)"

    total=0
    passed=0
    failed=0
    failed_names=()

    for entry in "$base_dir"/*; do
        [[ -d "$entry" && -e "$entry/.git" ]] || continue
        toc_found=0
        for toc in "$entry"/*.toc "$entry"/addons/*/*.toc; do
            if [[ -f "$toc" ]]; then
                toc_found=1
                break
            fi
        done
        (( toc_found == 1 )) || continue

        total=$((total + 1))
        name="${entry##*/}"
        echo "=== $name ==="
        if audit_single "$entry"; then
            passed=$((passed + 1))
        else
            failed=$((failed + 1))
            failed_names+=("$name")
        fi
    done

    echo ""
    echo "Summary: $passed/$total passed, $failed failed."
    if (( failed > 0 )); then
        echo "Failed repos: ${failed_names[*]}" >&2
        exit 1
    fi
    exit 0
fi

if [[ $# -ne 1 ]]; then
    usage
    exit 2
fi

audit_single "$1"
