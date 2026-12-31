# __ADDON_NAME__ repository instructions

The global `wow-addons` plugin rules in `crabbiepants/wow-forever-devkit/rules/AGENTS.md` are authoritative for cross-addon policy (owner workflow, product/backward-compatibility discipline, native WoW Forever UI & API rules, performance/memory, testing, AddOns sync, and Git/release standards).
This file contains only __ADDON_NAME__-specific details and must not duplicate or override the shared devkit rules.
Exceptions must be explicit and project-specific (`OneMoreQuest` is the only named exception for AddonSim; do not infer it for this addon).

## Goal and scope

- Addon name: `__ADDON_NAME__`
- Describe what this addon does for the player, what good defaults look like, and what stays out of scope.

## Project-specific details

- Distributable files: list the `.toc`, `.lua`, and asset files shipped to `Interface/AddOns/__ADDON_NAME__`.
- Test commands: list the standalone Lua test command(s) and any local `wow-ui-sim` wrapper script.
- Repo hooks (run once after cloning): `git config core.hooksPath .githooks`
- Live game sync: `./tools/link.sh` (macOS) or `.\tools\link.ps1` (Windows).
