# Testing, Simulator, and Machine Setup Reference

## `wow-ui-sim` (WoW Forever profile, Interface `16001`)

All standard addons run client tests through `crabbiepants/wow-forever-devkit/.github/workflows/wow-ui-sim.yml@main`, which uses the WoW Forever image `ghcr.io/crabbiepants/wow-ui-sim-forever:0.1.44` (built from upstream `Osso/wow-ui-sim` `v0.1.44` and pinned `Gethe/wow-ui-source` Forever UI).

### Option 1 (recommended locally): Native `WoW Sim Forever` (zero Docker)

Install or update the native app once per version:
- macOS Apple Silicon: `./scripts/update-sim.sh` (installs `WoW Sim Forever.app` from `wow-ui-sim-v0.1.44-forever-macos-aarch64.dmg`)
- Windows 11: `.\scripts\update-sim.ps1` (installs portable `wow-sim.exe` from `wow-ui-sim-v0.1.44-forever-windows-x86_64.zip` to `%LOCALAPPDATA%\Programs\WoW Sim Forever`; pass `-Installer` for `-setup.exe`)

Run addon tests directly with no Docker or VM overhead (auto-detects native `WoW Sim Forever`, falls back to Docker):
```sh
./scripts/run-sim.sh /path/to/<AddonName>
```
On Windows 11:
```powershell
.\scripts\run-sim.ps1 -AddonDir C:\path\to\<AddonName>
```
Native runs pass `--allow-ui-version-mismatch` so the simulator stays synced with your installed Battle.net WoW Forever CASC client data even when Blizzard ships minor builds ahead of the simulator pin.

### Option 2 (CI and fallback): Forever Docker image

```sh
docker run --rm --platform linux/amd64 \
  -v "$PWD:/app/Interface/AddOns/<AddonName>" \
  ghcr.io/crabbiepants/wow-ui-sim-forever:0.1.44 run-tests <AddonName>
```
Omit `--platform linux/amd64` on x86_64 Linux/Windows hosts.

### Keeping up to date

- **Blizzard UI builds:** automatic locally when using native `WoW Sim Forever` with `--allow-ui-version-mismatch`.
- **Upstream `Osso/wow-ui-sim` releases:** run `./scripts/update-sim.sh --bump` (or `.\scripts\update-sim.ps1 -Bump`) to check the latest release, update the version pin across the devkit, and run `./scripts/test-self.sh`. Push to `main` so `build-forever-image.yml` publishes the new GHCR tag, then run `./scripts/update-sim.sh` locally.

### Test authoring and limits

- Keep client-level tests under `tests/*.lua` using the simulator's built-in `test` / `async_test` assertions (do not import simulator internals into the addon). Focus them on TOC loading, addon globals, slash commands, frame/XML behavior, events, SavedVariables, and rendered UI.
- **Live-game caveat:** even on the WoW Forever (`16001`) profile, simulated runs do not replace live WoW Forever checks for real combat lockdown, secret values, and in-game visuals/assets.
- **AddonSim retirement:** except for the named `OneMoreQuest` exception (deeply integrated with AddonTest), AddonSim (`wow-client-sim`) is retired. Do not add `addonsim.config.ts`, `sim/scenarios/`, or AddonSim dependencies to addon repos.

## New-machine setup checklist

1. Install **Git**, **Lua 5.1** (available as `lua`), and the **GitHub CLI** (`gh`, signed in as `crabbiepants`, never a work account). Bun and Docker are optional.
2. Clone `crabbiepants/wow-forever-devkit` and link it as an Antigravity plugin:
   - macOS: `./scripts/install-plugin.sh`
   - Windows: `.\scripts\install-plugin.ps1`
3. Install native `WoW Sim Forever` (zero Docker):
   - macOS Apple Silicon: `./scripts/update-sim.sh`
   - Windows 11: `.\scripts\update-sim.ps1`
4. Configure each addon repo (done automatically by `bootstrap-addon.sh`):
   ```sh
   git config user.name "crabbiepants"
   git config user.email "16806432+crabbiepants@users.noreply.github.com"
   git config pull.rebase true
   git config merge.ff only
   git config core.hooksPath .githooks   # or tools/hooks if the repo uses tools/hooks
   ```
5. Link each addon into WoW Forever's `Interface/AddOns/` once per computer:
   - macOS: `./tools/link.sh` (pass `--game` to override `/Applications/World of Warcraft/_forever_`)
   - Windows: `.\tools\link.ps1` (pass `-Game` to override `%ProgramFiles(x86)%\World of Warcraft\_forever_`)
   - Remove or ignore the addon in the CurseForge desktop app on that machine so it cannot overwrite the linked repo.
