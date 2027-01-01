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
    "$repo/scripts/run-sim.sh"
    "$repo/scripts/test-self.sh"
    "$repo/scripts/update-sim.sh"
    "$repo/skills/see-game/scripts/see.sh"
    "$repo/template/tools/link.sh"
)
py_files=(
    "$repo/skills/optimize/scripts/scan-perf.py"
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
for f in "${py_files[@]}"; do
    python3 -m py_compile "$f" || fail "py_compile failed: $f"
    [[ -x "$f" ]] || fail "Not executable: $f"
done
pass "bash -n / sh -n / py_compile and execute bits on all scripts and hooks"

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

skills_dir = os.path.join(repo, "skills")
skill_count = 0
for entry in sorted(os.listdir(skills_dir)):
    entry_path = os.path.join(skills_dir, entry)
    if not os.path.isdir(entry_path):
        continue
    skill_md = os.path.join(entry_path, "SKILL.md")
    assert os.path.isfile(skill_md), f"Missing SKILL.md in skills/{entry}"
    with open(skill_md, "r", encoding="utf-8") as fh:
        text = fh.read()
    assert text.startswith("---\n"), f"skills/{entry}/SKILL.md missing YAML frontmatter"
    fm_end = text.find("\n---", 4)
    assert fm_end != -1, f"skills/{entry}/SKILL.md unterminated YAML frontmatter"
    fm = text[4:fm_end]
    name_val = None
    for line in fm.splitlines():
        if line.startswith("name:"):
            name_val = line.split(":", 1)[1].strip().strip("\"'")
            break
    assert name_val == entry, f"skills/{entry}/SKILL.md frontmatter name '{name_val}' != dir '{entry}'"
    skill_count += 1

print(f"  PASS  plugin.json valid, logo PNG {width}x{height}, rules/AGENTS.md {rules_size} bytes, {skill_count} skills valid")
PY

echo "=== 3. wow-ui-sim version pin consistency ==="
wf="$repo/.github/workflows/wow-ui-sim.yml"
image_ver="$(sed -nE 's/.*ghcr\.io\/crabbiepants\/wow-ui-sim-forever:([0-9]+\.[0-9]+\.[0-9]+).*/\1/p' "$wf")"
[[ -n "$image_ver" ]] || fail "Could not parse ghcr.io/crabbiepants/wow-ui-sim-forever version from $wf"
grep -qF "ARG WOW_UI_SIM_VERSION=${image_ver}" "$repo/docker/Dockerfile.forever" || fail "docker/Dockerfile.forever out of sync with ${image_ver}"
grep -qF "WOW_UI_SIM_VERSION=\"${image_ver}\"" "$repo/scripts/run-sim.sh" || fail "scripts/run-sim.sh out of sync with ${image_ver}"
grep -qF "\$WowUiSimVersion = \"${image_ver}\"" "$repo/scripts/run-sim.ps1" || fail "scripts/run-sim.ps1 out of sync with ${image_ver}"
grep -qF "WOW_UI_SIM_VERSION=\"${image_ver}\"" "$repo/scripts/update-sim.sh" || fail "scripts/update-sim.sh out of sync with ${image_ver}"
grep -qF "\$WowUiSimVersion = \"${image_ver}\"" "$repo/scripts/update-sim.ps1" || fail "scripts/update-sim.ps1 out of sync with ${image_ver}"
grep -qF "ghcr.io/crabbiepants/wow-ui-sim-forever:${image_ver}" "$repo/README.md" || fail "README.md out of sync with ${image_ver}"
grep -qF "ghcr.io/crabbiepants/wow-ui-sim-forever:${image_ver}" "$repo/skills/bootstrap-addon/references/testing-and-setup.md" || fail "testing-and-setup.md Docker tag out of sync with ${image_ver}"
pass "wow-ui-sim Forever pinned consistently at ${image_ver}"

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

# 5g. scan-perf.py deterministic dirty + clean fixtures
mkdir -p "$tmp_dir/DirtyAddon/Locales"
cat > "$tmp_dir/DirtyAddon/DirtyAddon.toc" <<'EOF'
## Interface: 16001
## Title: DirtyAddon
## SavedVariables: DirtyAddonDB
Locales/frFR.lua
Core.lua
EOF
cat > "$tmp_dir/DirtyAddon/Locales/frFR.lua" <<'EOF'
local _, ns = ...
ns.L = { hello = "bonjour" }
EOF
cat > "$tmp_dir/DirtyAddon/Core.lua" <<'EOF'
local _, ns = ...
DirtyAddonDB = DirtyAddonDB or {}
LeakedGlobal = 1

local panel = CreateFrame("Frame", "DirtyPanel", UIParent, "ButtonFrameTemplate")
panel:RegisterEvent("ADDON_LOADED")
panel:RegisterEvent("UNIT_AURA")
panel:SetScript("OnUpdate", function() end)
C_Timer.NewTicker(1, function() end)

local function badHot(...)
    for _, v in ipairs({ 1, 2, 3 }) do
        local x = select(v, ...)
        local name = GetItemInfo(x)
        panel.title:SetText(string.format("%s", tostring(name)))
    end
end

local function layoutRows(rows)
    for i = 1, #rows do
        rows[i]:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -i * 20)
        rows[i]:Hide()
    end
end
EOF

python3 - "$repo/skills/optimize/scripts/scan-perf.py" "$tmp_dir/DirtyAddon" <<'PY'
import json, subprocess, sys

scanner, target = sys.argv[1], sys.argv[2]
proc = subprocess.run(
    [sys.executable, scanner, "--format", "json", target],
    capture_output=True, text=True, check=True,
)
data = json.loads(proc.stdout)
counts = data["counts"]
expected = {
    "ALLOC-SELECT-LOOP",
    "ALLOC-THROWAWAY",
    "EAGER-FRAME",
    "EVENT-ONESHOT",
    "EVENT-UNIT",
    "HIDE-ANCHORS",
    "LOCALE-GUARD",
    "ONUPDATE-ALWAYS",
    "STRING-FORMAT-TEXT",
    "TIMER-UNGUARDED",
    "TOOLTIP-FASTREJECT",
}
if data["luac_status"].startswith("OK"):
    expected.add("LUA-GLOBAL")
    assert all(
        f["rule_id"] != "LUA-GLOBAL" or "DirtyAddonDB" not in f["message"]
        for f in data["findings"]
    ), "SavedVariables global should be allowlisted"

missing = expected - set(counts.keys())
assert not missing, f"scan-perf.py missed expected rules: {sorted(missing)} (got {counts})"

proc_noluac = subprocess.run(
    [sys.executable, scanner, "--no-luac", "--format", "json", target],
    capture_output=True, text=True, check=True,
)
data_noluac = json.loads(proc_noluac.stdout)
assert data_noluac["luac_status"] == "SKIP (--no-luac)", data_noluac["luac_status"]
PY

mkdir -p "$tmp_dir/CleanAddon/Locales"
cat > "$tmp_dir/CleanAddon/CleanAddon.toc" <<'EOF'
## Interface: 16001
## Title: CleanAddon
## SavedVariables: CleanAddonDB
Locales/frFR.lua
Core.lua
EOF
cat > "$tmp_dir/CleanAddon/Locales/frFR.lua" <<'EOF'
if GetLocale() ~= "frFR" then return end
local _, ns = ...
ns.L = { hello = "bonjour" }
EOF
cat > "$tmp_dir/CleanAddon/Core.lua" <<'EOF'
local _, ns = ...
CleanAddonDB = CleanAddonDB or {}
local ITEMS = { 1, 2, 3 }
local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterUnitEvent("UNIT_AURA", "player")
f:SetScript("OnEvent", function(self, event)
    if event == "ADDON_LOADED" then
        self:UnregisterEvent("ADDON_LOADED")
    end
end)

local function cleanHelper(rows)
    for i = 1, #ITEMS do
        local id = C_Item.GetItemInfoInstant(ITEMS[i])
        if id then
            rows[i]:SetFormattedText("%d", id)
        end
        rows[i]:ClearAllPoints()
        rows[i]:Hide()
    end
end
EOF

python3 - "$repo/skills/optimize/scripts/scan-perf.py" "$tmp_dir/CleanAddon" <<'PY'
import json, subprocess, sys

scanner, target = sys.argv[1], sys.argv[2]
proc = subprocess.run(
    [sys.executable, scanner, "--format", "json", target],
    capture_output=True, text=True, check=True,
)
data = json.loads(proc.stdout)
assert data["total_findings"] == 0, f"Expected 0 findings on CleanAddon, got: {data['findings']}"
PY
pass "scan-perf.py dirty and clean fixture tests"

echo "All self-checks passed."
