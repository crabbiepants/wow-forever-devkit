# WoW Forever Devkit

Shared rules, agent skills, addon bootstrap templates, drift audits, and reusable GitHub Actions workflows for **WoW Forever** (`Interface: 16001`, Lua 5.1) addon repositories.

Desktop utilities (one-click WoW Forever launcher and parallel repo syncer) live separately in `wow-forever-tools`.

## Install as a plugin

Clone this repository locally, then link it into Antigravity once per computer:

- **macOS:**
  ```sh
  ./scripts/install-plugin.sh
  ```
- **Windows (PowerShell, no admin required):**
  ```powershell
  .\scripts\install-plugin.ps1
  ```

This links the repo to `~/.gemini/config/plugins/wow-addons` (macOS) or `%USERPROFILE%\.gemini\config\plugins\wow-addons` (Windows) so `git pull` updates your global rules and skills automatically. Pass `--sync-copilot` (macOS) or `-SyncCopilot` (Windows) to also symlink `skills/*` into `~/.copilot/skills/`.

## Included skills

- `bootstrap-addon`: scaffold a new or existing addon repo, configure git hooks/identity, and audit addons for drift.
- `code-review`: holistic architecture, clone cleanup, Lua 5.1 / WoW Forever efficiency, and in-Lua benchmarking.
- `create-story`: GitHub issue/story authoring with testable Given/When/Then acceptance criteria.
- `release-curseforge`: end-to-end GitHub Actions + BigWigs packager release workflow with copy review gates.
- `see-game`: cross-platform WoW window capture (`scripts/see.sh` on macOS, `scripts/see.ps1` on Windows) with OS troubleshooting and UI polish checks.
- `update-pictures`: diff-driven screenshot refresh, visual polish check, and CurseForge gallery update workflow.

## Bootstrap and audit addon repos

Add canonical instructions, hooks, link scripts, CI caller, and load smoke test to an **existing** addon repo (never overwrites existing files):

```sh
./scripts/bootstrap-addon.sh /path/to/AddonRepo AddonName
```

Scaffold a **brand-new** addon repo from scratch (creates `.toc`, starter `.lua`, `.pkgmeta`, `.gitignore`, git init, hooks, and identity config):

```sh
./scripts/bootstrap-addon.sh --new /path/to/NewAddon NewAddon
```

Audit one addon repo, or every sibling addon repo in a parent directory:

```sh
./scripts/audit-addon.sh /path/to/AddonRepo
./scripts/audit-addon.sh --all /path/to/Developer
```

**Named policy exception:** `OneMoreQuest` is explicitly exempt from `wow-ui-sim` migration and AddonSim retirement because it retains AddonSim for its AddonTest integration. Both `bootstrap-addon.sh` and `audit-addon.sh` honor this exception without inferring exceptions for other addons.

## Reusable GitHub Actions workflows

Because this repository is public, both public and private addon repositories can call its reusable workflows directly:

### 1. WoW UI Sim smoke test (`wow-ui-sim.yml`)

```yaml
jobs:
  smoke:
    uses: crabbiepants/wow-forever-devkit/.github/workflows/wow-ui-sim.yml@main
    with:
      addon: AddonName
```

Currently pinned to `osso/wow-ui-sim@v0.1.43` (`image-tag: 0.1.43`). Update both together in `.github/workflows/wow-ui-sim.yml` and validate via `./scripts/test-self.sh`. Note that the published `0.1.43` image uses the **Retail profile**, so treat it as a simulator smoke test and retain a live WoW Forever in-game check.

### 2. Lua 5.1 syntax & unit tests (`lua-tests.yml`)

```yaml
jobs:
  lua-tests:
    uses: crabbiepants/wow-forever-devkit/.github/workflows/lua-tests.yml@main
    with:
      syntax-files: "AddonName.lua tests/addon.lua tests/load.lua"
      test-commands: |
        lua5.1 tests/addon.lua
```

### 3. Guarded CurseForge release (`release-curseforge.yml`)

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

Validates tag vs. `.toc` `## Version`, `CHANGELOG.md` notes, `CF_API_KEY` presence, optional Lua 5.1 tests, and exact BigWigs packager zip contents. Running via `workflow_dispatch` executes the full dry-run without uploading.

## Self-check

Validate scripts, manifest, version pins, privacy guards, and bootstrap/audit fixtures locally:

```sh
./scripts/test-self.sh
```
