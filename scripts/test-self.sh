#!/usr/bin/env bash
# Self-verification suite for wow-forever-devkit:
#   1. Shell syntax & shellcheck (when available)
#   2. plugin.json schema, logo existence, and rules size budget
#   3. wow-ui-sim version pin consistency across workflow and docs
#   4. Privacy and stale-reference checks
#   5. End-to-end bootstrap-addon.sh and audit-addon.sh fixture tests
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
repo="$(cd "$script_dir/.." && pwd -P)"

pass() { printf '  PASS  %s\n' "$1"; }
fail() { printf '  FAIL  %s\n' "$1" >&2; exit 1; }

echo "=== 1. Shell syntax & lint ==="
sh_files=(
    "$repo/scripts/audit-addon.sh"
    "$repo/scripts/bootstrap-addon.sh"
    "$repo/scripts/install-plugin.sh"
    "$repo/scripts/test-self.sh"
    "$repo/skills/see-game/scripts/see.sh"
    "$repo/template/tools/link.sh"
)
hook_files=(
    "$repo/.githooks/pre-commit"
    "$repo/.githooks/pre-push"
    "$repo/template/.githooks/pre-commit"
    "$repo/template/.githooks/pre-push"
)

for f in "${sh_files[@]}"; do
    bash -n "$f" || fail "bash -n failed: $f"
    [[ -x "$f" ]] || fail "Not executable: $f"
done
for f in "${hook_files[@]}"; do
    sh -n "$f" || fail "sh -n failed: $f"
    [[ -x "$f" ]] || fail "Not executable: $f"
done
pass "bash -n / sh -n and execute bits on all scripts and hooks"

if command -v shellcheck >/dev/null 2>&1; then
    shellcheck -S warning "${sh_files[@]}" "${hook_files[@]}" || fail "shellcheck reported warnings"
    pass "shellcheck clean"
else
    echo "  SKIP  shellcheck not installed locally"
fi

echo "=== 2. Manifest, logo, and rules budget ==="
python3 - "$repo" <<'PY'
import json, os, struct, sys

repo = sys.argv[1]
manifest_path = os.path.join(repo, "plugin.json")
with open(manifest_path, "r", encoding="utf-8") as fh:
    data = json.load(fh)

allowed = {
    "name", "displayName", "description", "version", "author",
    "homepage", "repository", "logo", "suggestedPrompts", "disabled",
}
unknown = set(data.keys()) - allowed
assert not unknown, f"Unknown plugin.json fields: {sorted(unknown)}"
assert data.get("name") == "wow-addons", f"Unexpected plugin name: {data.get('name')}"
assert isinstance(data.get("description"), str) and data["description"].strip(), "Missing description"

prompts = data.get("suggestedPrompts", [])
assert 1 <= len(prompts) <= 3 and all(isinstance(p, str) and p.strip() for p in prompts), \
    f"Invalid suggestedPrompts: {prompts}"

logo_rel = data.get("logo")
assert logo_rel, "Missing logo field"
logo_path = os.path.join(repo, logo_rel)
assert os.path.isfile(logo_path), f"Logo file not found: {logo_path}"
with open(logo_path, "rb") as fh:
    sig = fh.read(24)
assert sig[:8] == b"\x89PNG\r\n\x1a\n", "Logo is not a valid PNG"
width, height = struct.unpack(">II", sig[16:24])
assert width == height and width >= 128, f"Logo must be square >=128px, got {width}x{height}"

rules_path = os.path.join(repo, "rules", "AGENTS.md")
rules_size = os.path.getsize(rules_path)
assert rules_size <= 12000, f"rules/AGENTS.md too large ({rules_size} bytes; target <= 12000)"
print(f"  PASS  plugin.json valid, logo PNG {width}x{height}, rules/AGENTS.md {rules_size} bytes")
PY

echo "=== 3. wow-ui-sim version pin consistency ==="
wf="$repo/.github/workflows/wow-ui-sim.yml"
action_ver="$(sed -nE 's/.*osso\/wow-ui-sim@v([0-9]+\.[0-9]+\.[0-9]+).*/\1/p' "$wf")"
image_ver="$(sed -nE 's/.*image-tag:[[:space:]]*([0-9]+\.[0-9]+\.[0-9]+).*/\1/p' "$wf")"
[[ -n "$action_ver" && "$action_ver" == "$image_ver" ]] || fail "Workflow version mismatch: action=$action_ver image=$image_ver"
grep -qF "osso/wow-ui-sim@v${action_ver}" "$repo/README.md" || fail "README.md out of sync with v${action_ver}"
grep -qF "image-tag: ${image_ver}" "$repo/README.md" || fail "README.md image-tag out of sync with ${image_ver}"
grep -qF "osso/wow-ui-sim@v${action_ver}" "$repo/skills/bootstrap-addon/references/testing-and-setup.md" || fail "testing-and-setup.md out of sync with v${action_ver}"
grep -qF "ghcr.io/osso/wow-ui-sim:${image_ver}" "$repo/skills/bootstrap-addon/references/testing-and-setup.md" || fail "testing-and-setup.md Docker tag out of sync with ${image_ver}"
pass "wow-ui-sim pinned consistently at ${action_ver}"

echo "=== 4. Privacy & stale-reference checks ==="
if grep -rnE '(/Users/[^/]+/|C:\\Users\\[^\\]+\\)' \
    "$repo/README.md" "$repo/plugin.json" "$repo/rules" "$repo/skills" "$repo/template" "$repo/.github"; then
    fail "Found personal user path in repository files"
fi
if grep -rnF 'wow-addons-plugin' \
    "$repo/README.md" "$repo/plugin.json" "$repo/rules" "$repo/skills" "$repo/template" "$repo/.github"; then
    fail "Found stale wow-addons-plugin reference"
fi
pass "No personal user paths or stale wow-addons-plugin references"

echo "=== 5. Bootstrap and audit fixture tests ==="
tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/wow-devkit-test.XXXXXX")"
trap 'rm -rf "$tmp_dir"' EXIT

# 5a. Brand-new addon bootstrap + idempotent re-run
"$repo/scripts/bootstrap-addon.sh" --new --no-git-config "$tmp_dir/SampleAddon" SampleAddon >/dev/null
[[ -f "$tmp_dir/SampleAddon/SampleAddon.toc" ]] || fail "Missing SampleAddon.toc"
[[ -f "$tmp_dir/SampleAddon/SampleAddon.lua" ]] || fail "Missing SampleAddon.lua"
[[ -f "$tmp_dir/SampleAddon/CLAUDE.md" ]] || fail "Missing CLAUDE.md"
[[ -x "$tmp_dir/SampleAddon/tools/link.sh" ]] || fail "tools/link.sh not executable"
[[ -x "$tmp_dir/SampleAddon/.githooks/pre-commit" ]] || fail ".githooks/pre-commit not executable"
[[ -x "$tmp_dir/SampleAddon/.githooks/pre-push" ]] || fail ".githooks/pre-push not executable"
# Re-running should skip existing files and still pass
"$repo/scripts/bootstrap-addon.sh" --no-git-config "$tmp_dir/SampleAddon" SampleAddon >/dev/null 2>&1
pass "bootstrap-addon.sh --new and idempotent re-run"

# 5b. Mixed-case AddonSim detection (regression test for case-sensitive grep bug)
cp -R "$tmp_dir/SampleAddon" "$tmp_dir/BadMixedCase"
echo "Run AddonSim check before committing." > "$tmp_dir/BadMixedCase/notes.md"
if "$repo/scripts/audit-addon.sh" "$tmp_dir/BadMixedCase" >/dev/null 2>&1; then
    fail "audit-addon.sh failed to catch mixed-case AddonSim reference"
fi
pass "audit-addon.sh catches mixed-case AddonSim reference"

# 5c. Stale wow-addons-plugin reference detection
cp -R "$tmp_dir/SampleAddon" "$tmp_dir/BadStaleRef"
echo "See crabbiepants/wow-addons-plugin" >> "$tmp_dir/BadStaleRef/README.md"
if "$repo/scripts/audit-addon.sh" "$tmp_dir/BadStaleRef" >/dev/null 2>&1; then
    fail "audit-addon.sh failed to catch stale wow-addons-plugin reference"
fi
pass "audit-addon.sh catches stale wow-addons-plugin reference"

# 5d. Missing CLAUDE.md in .pkgmeta detection
cp -R "$tmp_dir/SampleAddon" "$tmp_dir/BadPkgmeta"
grep -v 'CLAUDE.md' "$tmp_dir/BadPkgmeta/.pkgmeta" > "$tmp_dir/BadPkgmeta/.pkgmeta.tmp"
mv "$tmp_dir/BadPkgmeta/.pkgmeta.tmp" "$tmp_dir/BadPkgmeta/.pkgmeta"
if "$repo/scripts/audit-addon.sh" "$tmp_dir/BadPkgmeta" >/dev/null 2>&1; then
    fail "audit-addon.sh failed to catch CLAUDE.md missing from .pkgmeta"
fi
pass "audit-addon.sh catches CLAUDE.md missing from .pkgmeta"

# 5e. OneMoreQuest refusal & relative-path '.' exception
mkdir -p "$tmp_dir/OneMoreQuest/addons/OneMoreQuest"
git -C "$tmp_dir/OneMoreQuest" init -b main >/dev/null
touch "$tmp_dir/OneMoreQuest/addons/OneMoreQuest/OneMoreQuest.toc"
if "$repo/scripts/bootstrap-addon.sh" --no-git-config "$tmp_dir/OneMoreQuest" OneMoreQuest >/dev/null 2>&1; then
    fail "bootstrap-addon.sh failed to refuse OneMoreQuest"
fi
(cd "$tmp_dir/OneMoreQuest" && "$repo/scripts/audit-addon.sh" .) >/dev/null
pass "OneMoreQuest refusal and relative-path '.' audit exception"

# 5f. --all sweep over clean parent directory
mkdir -p "$tmp_dir/parent"
cp -R "$tmp_dir/SampleAddon" "$tmp_dir/parent/SampleAddon"
cp -R "$tmp_dir/OneMoreQuest" "$tmp_dir/parent/OneMoreQuest"
"$repo/scripts/audit-addon.sh" --all "$tmp_dir/parent" >/dev/null
pass "audit-addon.sh --all multi-repo sweep"

echo "All self-checks passed."
