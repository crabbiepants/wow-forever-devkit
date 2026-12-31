# Testing, Simulator, and Machine Setup Reference

## `wow-ui-sim` details and profile limits

- Use `wow-ui-sim` as an external, pinned tool via the reusable workflow `crabbiepants/wow-forever-devkit/.github/workflows/wow-ui-sim.yml@main` (currently `osso/wow-ui-sim@v0.1.43`, `image-tag: 0.1.43`) or the matching Docker image locally. Never clone it into addon repositories or rely on absolute local paths.
- Local Docker run (use `--platform linux/amd64` on Apple Silicon):
  ```sh
  docker run --rm --platform linux/amd64 \
    -v "$PWD:/app/Interface/AddOns/<AddonName>" \
    ghcr.io/osso/wow-ui-sim:0.1.43 run-tests <AddonName>
  ```
- Keep client-level tests under `tests/*.lua` using the simulator's built-in `test` / `async_test` assertions (do not import simulator internals into the addon). Focus them on TOC loading, addon globals, slash commands, frame/XML behavior, events, SavedVariables, and rendered UI.
- **Retail profile caveat:** published default `osso/wow-ui-sim` tags currently build the Retail profile, not `client-wowforever` (`WOW_UI_SIM_PROFILE=wowforever`). Treat ordinary `wow-ui-sim` CI as a simulator smoke test and always retain a live WoW Forever in-game check for client-specific APIs, combat lockdown, secret values, and assets.
- **AddonSim retirement:** except for the named `OneMoreQuest` exception (deeply integrated with AddonTest), AddonSim (`wow-client-sim`) is retired. Do not add `addonsim.config.ts`, `sim/scenarios/`, or AddonSim dependencies to addon repos.

## New-machine setup checklist

1. Install **Git**, **Lua 5.1** (available as `lua`), and the **GitHub CLI** (`gh`, signed in as `crabbiepants`, never a work account). Bun and Docker are optional.
2. Clone `crabbiepants/wow-forever-devkit` and link it as an Antigravity plugin:
   - macOS: `./scripts/install-plugin.sh`
   - Windows: `.\scripts\install-plugin.ps1`
3. Configure each addon repo (done automatically by `bootstrap-addon.sh`):
   ```sh
   git config user.name "crabbiepants"
   git config user.email "16806432+crabbiepants@users.noreply.github.com"
   git config pull.rebase true
   git config merge.ff only
   git config core.hooksPath .githooks   # or tools/hooks if the repo uses tools/hooks
   ```
4. Link each addon into WoW Forever's `Interface/AddOns/` once per computer:
   - macOS: `./tools/link.sh` (pass `--game` to override `/Applications/World of Warcraft/_forever_`)
   - Windows: `.\tools\link.ps1` (pass `-Game` to override `%ProgramFiles(x86)%\World of Warcraft\_forever_`)
   - Remove or ignore the addon in the CurseForge desktop app on that machine so it cannot overwrite the linked repo.
