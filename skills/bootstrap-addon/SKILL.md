---
name: bootstrap-addon
description: >-
  Bootstraps new or existing WoW Forever addon repositories with canonical AGENTS.md,
  CLAUDE.md, git hooks, live-game link scripts, and CI workflows, audits addon repos
  for policy drift, or installs the devkit plugin on a new machine. Use when the user
  asks to bootstrap/scaffold a new addon, add standard templates/hooks to an addon,
  audit one or all addon repos, or set up a new computer for WoW Forever development.
---

# Bootstrap and Audit WoW Forever Addons

Use the bundled scripts in this devkit repository to keep addon repos consistent without manual copy-pasting.

## 1. Bootstrap an addon repository

- **Existing addon repo** (creates missing canonical files without overwriting existing ones, configures local git identity/hooks, then runs an audit):
  ```sh
  bash <skill-dir>/../../scripts/bootstrap-addon.sh /path/to/AddonRepo AddonName
  ```
- **Brand-new addon repo** (also initializes Git on `main` and creates starter `<AddonName>.toc`, `<AddonName>.lua`, `.pkgmeta`, and `.gitignore`):
  ```sh
  bash <skill-dir>/../../scripts/bootstrap-addon.sh --new /path/to/NewAddon NewAddon
  ```
- Skip local `git config` updates with `--no-git-config` if needed (for example in temp/CI fixtures).
- `OneMoreQuest` is explicitly exempt (it retains AddonSim for AddonTest); the script refuses to migrate it.

## 2. Audit one or all addon repositories

- **Single repo:**
  ```sh
  bash <skill-dir>/../../scripts/audit-addon.sh /path/to/AddonRepo
  ```
- **All sibling addon repos in a directory:**
  ```sh
  bash <skill-dir>/../../scripts/audit-addon.sh --all /path/to/Developer
  ```

The audit verifies canonical files (`AGENTS.md`, `CLAUDE.md`, `.github/copilot-instructions.md`, `.github/workflows/wow-ui-sim.yml`, `tests/load.lua`, `tools/link.sh`, `tools/link.ps1`), devkit linkage, reusable workflow usage, `.pkgmeta` ignores for non-dot instruction files, unresolved placeholders, stale legacy plugin references, and prohibited obsolete AddonSim files or references.

## 3. Install this devkit on a new machine

- **macOS:** `bash <skill-dir>/../../scripts/install-plugin.sh` (add `--sync-copilot` to also link skills into `~/.copilot/skills/`).
- **Windows:** `powershell -ExecutionPolicy Bypass -File <skill-dir>\..\..\scripts\install-plugin.ps1` (add `-SyncCopilot` if needed).

## 4. Detailed references

For Docker `wow-ui-sim` flags, Retail vs. `client-wowforever` profile notes, AddonSim retirement rules, and the full new-machine setup checklist, read [testing-and-setup.md](./references/testing-and-setup.md).
