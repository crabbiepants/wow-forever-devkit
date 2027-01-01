# World of Warcraft Addon Projects

These rules apply whenever you are working in a World of Warcraft addon repository (a project with a `.toc` file). All addons target **WoW Forever** (`Interface: 16001`, Lua 5.1).

## Working with the owner

- Answer in plain words, short, with the point first. Say what changed and what to try in the game.
- Do the work instead of handing over steps. Use `gh` for GitHub, and the browser only for what can't be done another way.
- Look things up before saying them. If something was wrong, say so.
- Record important decisions, plans, and untested live-game checks in repo docs or GitHub issues—never leave them only in chat.
- Ask before force pushing, deleting files outside the project, or changing GitHub repo settings.

## Product discipline and backward compatibility

- **Critique every feature against the addon's goal** in the repo's local `AGENTS.md`: keep it simple, native-looking, and easy to use; drop anything outside scope.
- **Good defaults beat settings:** ask before adding a new setting, tab, or window.
- **Never break existing players:** any behavior change without user opt-in is a breaking change. Ask before changing or removing existing behavior, default new behavior-changing options off, and migrate saved settings cleanly on login.
- **Stop scope creep:** pause and suggest a separate story instead of bloating the current task.

## Native Blizzard UI and no hacks

If something can't be done cleanly with what Blizzard supports, say so and leave it out.

- Use Blizzard templates, art, fonts, and dialogs (`ButtonFrameTemplate`, `PanelTabButtonTemplate`, `UIPanelButtonTemplate`, `WowStyle1DropdownTemplate`, `StaticPopupDialogs`, `GameFont*`).
- Follow WoW Forever layout cues: consistent grid alignment, 22px standard button height, 8–12px panel insets, breathing room between text and borders/arrows, no clipping across class/race/locale variants, logical top-to-bottom flow.
- Avoid external libraries, custom skins, or bundled fonts unless the addon already uses them; ask before adding a library.
- Never replace Blizzard globals, functions, or frames; use `hooksecurefunc`, `HookScript`, or `TooltipDataProcessor` only when no event or API exists.
- Never mutate, hook, or parent directly onto Blizzard action buttons; keep glows/overlays as separate frames parented to `button:GetParent()` (fallback `UIParent`).
- No workarounds for combat lockdown, protected functions, or secret values. Follow Blizzard's addon policy (free, readable code, no in-game ads or donation prompts).
- Check licenses before reading other people's addons (some forbid AI use) and never copy their code.

## WoW Forever API and Lua 5.1

- Target **WoW Forever**, not Classic or Retail. Verify APIs, events, templates, spells, items, and stats against the `forever` branch of https://github.com/Gethe/wow-ui-source (`Interface/AddOns/Blizzard_APIDocumentationGenerated`) and confirm in the live game. Never guess.
- Check `InCombatLockdown()` before modifying macros, secure frames, or protected UI.
- Check `issecretvalue` before comparing or doing math on potentially secret combat values.
- Handle async data loading (`ITEM_DATA_LOAD_RESULT` / `SPELL_DATA_LOAD_RESULT`); don't assume item/spell/tooltip data is ready immediately.
- Prefer events over polling; debounce noisy bursts; use `OnUpdate` only for active interactive visuals (like dragging) and detach it immediately when done. Prefer IDs over localized names where practical.
- **Code hygiene:** keep everything `local` except SavedVariables, slash commands, named frames, and documented addon-prefixed public APIs. Respect Lua 5.1's 200-local top-level cap (`do ... end` blocks when needed). Write short *why* comments, fix root causes, delete dead code, and avoid speculative layers.
- **Player-facing copy:** plain, friendly, and short, using the game's own terms ("In combat", "Out of combat", "Well Fed").

## Performance and memory

- **Lazy by default:** defer frames, tabs, textures, and state until shown or enabled; skip work for disabled features or inapplicable classes/races.
- **Keep hot paths allocation-light:** hoist constant tables and helpers to module scope, reuse scratch/pooled tables and UI rows in place, and avoid per-call closures or throwaway tables.
- **Cache smartly:** fast-reject irrelevant items with `C_Item.GetItemInfoInstant` before reading tooltips, cache expensive lookups, and invalidate unconditionally on state-change events.
- **Clean up lifecycles & loops:** prefer native `AnimationGroup`s over `OnUpdate`, cancel/`nil` finished timers, unregister one-shot (`ADDON_LOADED`) and toggled-off events, bucket in a single pass, and skip work on hidden UI.
- **Benchmark optimizations:** run before/after in-Lua benchmarks (`os.clock` + `collectgarbage`) and report concrete time, allocation, and hot API call numbers (use `/optimize` for dedicated profiling, static scanning, and tradeoff benchmarking; use `/code-review` for architecture, DRY, and bug reviews).

## Testing and the `OneMoreQuest` exception

- **When to test:** run `luac -p`, the standalone Lua 5.1 suite, and `wow-ui-sim` tests (`tests/*.lua`) before syncing or committing whenever code, `.toc`, tests, or test workflows change. **Skip Lua and Docker runs for docs-only edits.**
- Add a regression test for every bug fix or new behavior, keeping standalone Lua 5.1 tests separate from `wow-ui-sim` client tests.
- Call `crabbiepants/wow-forever-devkit/.github/workflows/wow-ui-sim.yml@main` in CI (uses the WoW Forever `16001` image `ghcr.io/crabbiepants/wow-ui-sim-forever`). Locally, prefer native `WoW Sim Forever` via `scripts/run-sim.sh` (macOS) or `scripts/run-sim.ps1` (Windows 11), with Docker as fallback. Never silently count a skipped or unavailable simulator run as passing.
- Even on the WoW Forever profile, simulator runs do not replace live WoW Forever checks for real combat lockdown, secret values, and in-game visuals/assets; always state what still needs live verification.
- **Named exception (`OneMoreQuest` only):** AddonSim (`wow-client-sim`) is retired everywhere except `OneMoreQuest`, which intentionally retains AddonSim for its AddonTest integration. Do not apply `wow-ui-sim` migration or AddonSim removal to `OneMoreQuest`, and do not infer exceptions for any other addon.
- For visual UI changes or releases, use `/see-game` and `/update-pictures`. See `skills/bootstrap-addon/references/testing-and-setup.md` for full simulator and machine-setup details.

## Live game AddOns sync

- Always edit in the source repo, never inside `Interface/AddOns`.
- **Standard setup (link once per computer):** link `_forever_/Interface/AddOns/<AddonName>` via `./tools/link.sh` (macOS) or `.\tools\link.ps1` (Windows), and remove or ignore the addon in the CurseForge app so it won't overwrite your repo.
- **Unlinked fallback:** after functional tests pass (never copy on failure), copy only distributable files (never `.git`, `tests/`, `docs/`, or dev scripts) to `/Applications/World of Warcraft/_forever_/Interface/AddOns/<AddonName>` (macOS) or `%ProgramFiles(x86)%\World of Warcraft\_forever_\Interface\AddOns\<AddonName>` (Windows).
- Never edit the game's `WTF` folder while WoW is running.
- After syncing or pulling into a linked repo, tell the user whether `/reload` is enough or a full game restart is needed (required for a new addon folder, `.toc`, or image/texture changes).

## Git, privacy, packaging, and releases

- **Commit straight to `main`** for small, verified changes in a watched session; **use a PR** for larger, riskier, parallel, or unwatched multi-repo changes. Keep history straight-line (squash/rebase, no merge commits).
- Commit, push, tag, or upload to CurseForge **only when asked**. Write short, player-facing commit messages and never use `--no-verify`.
- **Privacy & identity:** never include tokens/secrets (`CF_API_KEY`, etc.), real names, personal/work emails, character names, or employer info in code, commits, issues, or public pages. Configure repos with `user.name crabbiepants`, the `crabbiepants` GitHub noreply email, `pull.rebase true`, `merge.ff only`, and repo git hooks (`core.hooksPath`). Preserve upstream `## Author` `.toc` headers where applicable.
- **Packaging (`.pkgmeta`):** list every non-dot, non-shipped file or folder (such as `AGENTS.md`, `CLAUDE.md`, `README.md`, `tests`, `tools`, `docs`) under `ignore`.
- **Releases:** follow `/release-curseforge` and push a `v*` tag only when asked.
