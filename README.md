<p align="center">
  <img src="assets/logo.png" alt="WoW Forever Devkit logo" width="140">
</p>

<h1 align="center">WoW Forever Devkit</h1>

<p align="center">
  <strong>The shared brain, toolbox, and CI backbone for building clean, native World of Warcraft: Forever addons with AI coding agents.</strong>
</p>

<p align="center">
  <a href="https://github.com/crabbiepants/wow-forever-devkit/actions/workflows/ci.yml"><img src="https://github.com/crabbiepants/wow-forever-devkit/actions/workflows/ci.yml/badge.svg" alt="Devkit CI"></a>
  <img src="https://img.shields.io/badge/WoW_Forever-Interface_16001-E0B354" alt="WoW Forever Interface 16001">
  <img src="https://img.shields.io/badge/Runtime-Lua_5.1-3B6EA5" alt="Lua 5.1">
  <img src="https://img.shields.io/badge/Platform-macOS_%7C_Windows-4B5563" alt="macOS and Windows">
</p>

---

## Why this exists

Building one World of Warcraft addon with AI coding agents is straightforward. Maintaining half a dozen **WoW Forever** (`Interface: 16001`, Lua 5.1) addons across macOS and Windows gets messy fast:

- Copy-pasted `AGENTS.md` files drift out of sync within weeks.
- Agents guess Retail or Classic APIs instead of verifying against WoW Forever, or slip in combat/frame hacks.
- Every repo ends up duplicating the same `AddOns` link scripts, Git hooks, packaging ignores, and CI YAML.
- Stuffing every checklist into always-on rules bloats context and makes agents *less* reliable.

**WoW Forever Devkit** solves all of that with one public, live-inherited parent repository. Install it once as an Antigravity plugin (with optional GitHub Copilot skill links), keep each addon repo thin and focused on its own code, and let the devkit handle shared guardrails, on-demand skills, scaffolding, drift audits, and reusable GitHub Actions.

---

## How it works

The devkit is organized into three layers so agents stay fast, accurate, and deterministic:

| Layer | Loaded when | What lives here |
| :--- | :--- | :--- |
| **Rules** ([`rules/AGENTS.md`](rules/AGENTS.md)) | **Every turn** *(kept lean at ~8 KB)* | Non-negotiable invariants: native Blizzard UI templates, no combat/secret-value hacks, verifying APIs against `Gethe/wow-ui-source`'s `forever` branch, Lua 5.1 hygiene, backward compatibility, and live-game sync discipline. |
| **Skills** ([`skills/`](skills/)) | **On demand** *(zero upfront bloat)* | Seven specialized runbooks for bootstrapping, Lua 5.1 code reviews, CPU/memory optimization & benchmarking, live WoW window capture, screenshot updates, guarded CurseForge releases, and GitHub story writing. |
| **Templates, scripts & CI** ([`template/`](template/), [`scripts/`](scripts/), [`.github/workflows/`](.github/workflows/)) | **Deterministic** *(enforced by code)* | One-command addon scaffolding, cross-repo drift audits, Git hooks that block bad emails or merge commits, and reusable GitHub Actions workflows. |

Every child addon only needs a short local `AGENTS.md` describing its player goal, shipped files, and test commands—plus 1-line `CLAUDE.md` (`@AGENTS.md`) and `.github/copilot-instructions.md` pointers so every coding agent reads the same source of truth.

---

## Included skills

Once installed, these skills activate automatically when you ask for them (or via slash commands):

- **`/bootstrap-addon`** — Spin up a brand-new WoW Forever addon from scratch, add standard templates and Git hooks to an existing repo, configure a new computer, or audit every sibling addon repo for drift in one command.
- **`/code-review`** - A holistic architecture, DRY, clone-cleanup, and latent-bug review tuned for Lua 5.1 and WoW Forever: catches logic/API bugs, stale cache invalidation, unintended `SETGLOBAL` leaks, and Lua 5.1's 200-local cap.
- **`/optimize`** - A deterministic 5-phase CPU, memory, GC churn, and startup optimization pass for WoW Forever addons: runs the static perf scanner (`scan-perf.py`), applies safe behavior-preserving fixes (Track A) gated by interleaved Lua 5.1 `os.clock()` + `collectgarbage()` benchmarks, and presents behavior-affecting tradeoffs (Track B) in a numbered decision table.
- **`/see-game`** — Takes a read-only picture of the live WoW window on macOS (`see.sh`) or Windows (`see.ps1`)—with pixel cropping, tooltip delay timers, OS-specific permission troubleshooting, and a native UI alignment/padding/clipping checklist. Never sends clicks or keys to the game.
- **`/update-pictures`** — Diffs your Lua/XML changes since each screenshot was saved so you only retake shots affected by visible UI changes, walks through matching framing one shot at a time, and helps update your CurseForge gallery safely.
- **`/release-curseforge`** — Full release runbook with an explicit copy-review gate (release notes, `README.md`, and CurseForge description) before bumping `.toc` versions, pushing a `v*` tag, verifying BigWigs packager zip contents, and updating live pages after CurseForge approval.
- **`/create-story`** — Turns a rough feature idea or bug report into a crisp GitHub issue with Background, Description, testable Given/When/Then acceptance criteria, and `(Try in the game)` callouts for live-client checks.

---

## Quick start

### 1. Install as a plugin (once per computer)

Clone this repository locally and run the installer for your OS:

- **macOS:**
  ```sh
  ./scripts/install-plugin.sh
  ```
- **Windows (PowerShell, no admin required):**
  ```powershell
  .\scripts\install-plugin.ps1
  ```

This creates a live symlink (macOS) or directory junction (Windows) at `~/.gemini/config/plugins/wow-addons` (or `%USERPROFILE%\.gemini\config\plugins\wow-addons`), so `git pull` updates your global rules and skills immediately. Pass `--sync-copilot` (macOS) or `-SyncCopilot` (Windows) to also link `skills/*` into `~/.copilot/skills/`.

### 2. Bootstrap a new or existing addon

**Brand-new addon from scratch** — initializes Git on `main`, creates a starter `Interface: 16001` `.toc` and `.lua`, `.pkgmeta`, `.gitignore`, `AGENTS.md`, `CLAUDE.md`, `.github/copilot-instructions.md`, cross-platform `tools/link.{sh,ps1}`, `.githooks/{pre-commit,pre-push}`, `tests/load.lua`, and the shared CI workflow, and configures local Git identity and `core.hooksPath`:

```sh
./scripts/bootstrap-addon.sh --new /path/to/MyAddon MyAddon
```

**Existing addon** — fills in only missing canonical files (never overwrites existing files), sets up Git hooks/config, and runs an audit:

```sh
./scripts/bootstrap-addon.sh /path/to/MyAddon MyAddon
```

### 3. Audit one or all addon repos for drift

Check a single repository, or sweep every WoW addon repo inside a parent folder in one shot:

```sh
./scripts/audit-addon.sh /path/to/MyAddon
./scripts/audit-addon.sh --all /path/to/Developer
```

The audit verifies canonical files, devkit linkage, reusable CI workflow usage, `.pkgmeta` exclusions for `AGENTS.md`/`CLAUDE.md`, unresolved `__ADDON_NAME__` placeholders, and prohibited obsolete AddonSim files or references.

> **Named policy exception:** `OneMoreQuest` is explicitly exempt from `wow-ui-sim` migration and AddonSim retirement because it is deeply integrated with AddonTest. Both `bootstrap-addon.sh` and `audit-addon.sh` honor this exception without inferring exceptions for other addons.

---

## Reusable GitHub Actions workflows

Because this repository is public, **both public and private** addon repos can call its workflows directly—no duplicated YAML or manual version bumps across repos.

### WoW UI Sim Forever tests (`wow-ui-sim.yml`)

Loads your addon from its `.toc` and runs `tests/*.lua` under the **WoW Forever (`1.60.1` / Interface `16001`)** profile using `ghcr.io/crabbiepants/wow-ui-sim-forever:0.1.44` (built from upstream `Osso/wow-ui-sim` release tarballs and pinned `Gethe/wow-ui-source` UI by [`.github/workflows/build-forever-image.yml`](.github/workflows/build-forever-image.yml)):

```yaml
jobs:
  smoke:
    uses: crabbiepants/wow-forever-devkit/.github/workflows/wow-ui-sim.yml@main
    with:
      addon: AddonName
```

Locally, prefer the native zero-Docker `WoW Sim Forever` app (macOS Apple Silicon `.dmg` or Windows 11 zip/installer):

```sh
./scripts/update-sim.sh            # Install or update native WoW Sim Forever (macOS)
./scripts/run-sim.sh /path/Addon   # Runs native WoW Sim Forever, falls back to Docker
```

On Windows 11, use `.\scripts\update-sim.ps1` and `.\scripts\run-sim.ps1`. To bump the pinned upstream `Osso/wow-ui-sim` version across the devkit, run `./scripts/update-sim.sh --bump` (or `.\scripts\update-sim.ps1 -Bump`), verify with `./scripts/test-self.sh`, and push to `main` so `build-forever-image.yml` publishes the new GHCR tag.

> **Simulator note:** Even on the WoW Forever (`16001`) profile, simulated runs do not replace live WoW Forever verification for real combat lockdown, secret values, and in-game visuals/assets.

### Lua 5.1 syntax & unit tests (`lua-tests.yml`)

Runs `luac5.1 -p` syntax checks and your standalone Lua 5.1 regression tests on Ubuntu:

```yaml
jobs:
  lua-tests:
    uses: crabbiepants/wow-forever-devkit/.github/workflows/lua-tests.yml@main
    with:
      syntax-files: "AddonName.lua tests/addon.lua tests/load.lua"
      test-commands: |
        lua5.1 tests/addon.lua
```

### Guarded CurseForge release (`release-curseforge.yml`)

Blocks bad releases before anything reaches CurseForge: verifies the `v*` tag matches `## Version` in your `.toc`, checks `CHANGELOG.md` has matching notes, confirms `CF_API_KEY` is set, runs optional Lua 5.1 tests, builds a dry-run zip with `BigWigsMods/packager`, diffs the exact file list inside the zip, and uploads only on tag pushes (`workflow_dispatch` runs the full dry-run without uploading):

```yaml
jobs:
  release:
    uses: crabbiepants/wow-forever-devkit/.github/workflows/release-curseforge.yml@main
    with:
      addon: AddonName
      expected-files: |
        AddonName/AddonName.lua
        AddonName/AddonName.toc
        AddonName/LICENSE.txt
      test-commands: |
        lua5.1 tests/addon.lua
    secrets:
      CF_API_KEY: ${{ secrets.CF_API_KEY }}
```

---

## Repository structure & self-checks

```text
wow-forever-devkit/
├── assets/logo.png              # Square plugin icon for Antigravity UI
├── plugin.json                  # Antigravity plugin manifest
├── rules/AGENTS.md              # Lean always-on cross-addon rules
├── skills/                      # On-demand agent skills & helper scripts
├── scripts/                     # bootstrap-addon, audit-addon, install-plugin, run-sim, update-sim, test-self
├── docker/                      # Dockerfile.forever (packages upstream Linux Forever release for CI)
├── template/                    # Canonical addon files, hooks, link scripts, --new starter
└── .github/workflows/           # Devkit CI, Forever image builder, reusable wow-ui-sim, lua-tests, release-curseforge
```

Run the built-in self-check suite (also enforced by [Devkit CI](.github/workflows/ci.yml)) after any change to validate shell syntax/`shellcheck`, `plugin.json`, logo dimensions, rules size budget, `wow-ui-sim` version pin alignment, privacy guards, and end-to-end bootstrap/audit fixtures:

```sh
./scripts/test-self.sh
```

Desktop companion utilities (the one-click WoW Forever Battle.net launcher and parallel addon repo sync app) live separately in `wow-forever-tools`.
