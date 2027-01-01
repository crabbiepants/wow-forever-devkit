---
name: code-review
description: >-
  Performs a holistic code review covering architecture, DRY and clone cleanup,
  dead code, cache correctness, latent bugs, and WoW Forever Lua 5.1 safety
  across a codebase (or recent changes in context of the whole project). Use
  when the user invokes /code-review or asks for a code review, architecture
  review, clone cleanup, or bug audit. For CPU/memory profiling and
  benchmarking, use /optimize.
---

# Code Review

Review the codebase holistically like a senior architect and code reviewer, focusing on clean structure, DRY/clone cleanup, dead code removal, and latent bugs without changing user-facing behavior. For dedicated CPU/memory profiling, static perf scanning (`scan-perf.py`), interleaved Lua 5.1 benchmarking, and behavior-affecting tradeoff analysis, use `/optimize`.

## 1. Scope and Mode

- **What to review:** If the user names a feature, branch, or uncommitted diff, review those changes in the context of the whole codebase (how they integrate, share helpers, invalidate caches, register events, and affect layout). Otherwise, review the entire codebase end to end.
- **Behavior-preserving by default:** Do not change user-facing functionality, settings, or UX unless fixing a confirmed latent bug (call those out clearly).
- **Edit vs. report:**
  - If the user asks to "just review", "audit", or "report first", present ranked findings and wait before editing.
  - Otherwise (bare `/code-review` or "review and clean up"), apply clear, safe, behavior-preserving improvements directly and list larger or riskier ideas separately as follow-ups.
- **Never commit or push** unless the user explicitly asks.

## 2. Holistic Review Checklist

1. **Architecture, DRY, and dead code**
   - Identify code clones and copy-pasted blocks alongside duplicated helpers, and consolidate genuinely repeated logic into a single shared function with one clear owner.
   - Remove unused defaults, dead helper functions, obsolete pre-release migrations, and shadowed locals.
   - Keep boundaries simple ("simple first, no layers for later"). Do not add abstractions that only serve hypothetical future needs.

2. **State, cache, and lifecycle correctness**
   - **Cache invalidation must be unconditional:** Clear cached values on the state-change events that invalidate them even when an optional feature is currently disabled, while still gating expensive rebuilds/queues on the feature being enabled.
   - Check caches holding API results that can change over time (ranks, slots, learned spells, specs) so they never go stale, and never poison caches with `false` while async item/spell data is still loading.
   - Check error/state transitions when features toggle off and back on, when events are dynamically re-registered, or when prerequisites are missing.

3. **Latent bugs and edge cases**
   - Check pattern/regex syntax for the target language (in Lua 5.1, no PCRE `(?:...)`, lookaheads, or alternations).
   - Check API call signatures and return counts against the target runtime version (do not assume older or newer API shapes).
   - Watch for `nil == nil` accidental matches when both sides of a comparison can return `nil`.
   - Watch for Lua `cond and a or b` ternary bugs where `a` can legitimately be `nil` or `false`.

4. **Performance handoff**
   - Do not duplicate `/optimize`'s profiling, static scan, or benchmarking pass here. If you spot obvious idle `OnUpdate` loops, unbounded caches, or hot-path allocation issues while reviewing, note them briefly and suggest running `/optimize` (or fix trivial one-line hazards directly).

## 3. WoW Addon / Lua 5.1 Checks

Run these whenever the workspace contains a `.toc` file:

1. **Client simulation checks (`wow-ui-sim`, or AddonSim for `OneMoreQuest`)**
   - For standard addons, run the repository's pinned `wow-ui-sim` smoke/behavior tests under `tests/*.lua` (for example, `bun run test:sim` or the pinned `ghcr.io/osso/wow-ui-sim` Docker command from `AGENTS.md`, using `--platform linux/amd64` on Apple Silicon). Do not treat a default Retail-profile `wow-ui-sim` image as proof of WoW Forever compatibility; keep a live Forever check for client-specific APIs, combat/protection, and assets.
   - **Exception:** `OneMoreQuest` intentionally retains AddonSim (`bun run test`, `bun addonsim check`) for its AddonTest integration; follow its `CLAUDE.md` instead of `wow-ui-sim`.
   - If Docker or the simulator is unavailable, report that explicitly and never silently count simulated behavior as verified.

2. **Bytecode, local budget, and global leaks**
   - Check syntax: `luac -p <file.lua>`.
   - Check main-chunk local slots against Lua 5.1's hard 200-local cap:
     `luac -l -p <file.lua> | awk '/^main </{print; m=1; next} /^function </{m=0} m && /locals/{print}'`
     When close to 200 (or leaving tight headroom), wrap self-contained subsystems in `do ... end` blocks and export only the needed forward-declared locals.
   - Audit unintended global writes:
     `luac -l -p <file.lua> | grep SETGLOBAL`
     Confirm every `SETGLOBAL` is intentional (such as `SLASH_*` or SavedVariables).

3. **WoW API and Forever (Interface 16001) safety**
   - Check combat lockdown guards (`InCombatLockdown()`) before modifying macros, secure frames, or protected UI.
   - Check `issecretvalue` guards before comparing or doing math on potentially secret values.
   - Check `IsForbidden()` before querying or iterating unknown child/nameplate frames.
   - Never mutate Blizzard action buttons or replace Blizzard frames/functions directly; use overlay frames, `hooksecurefunc`, or `HookScript`.
   - Confirm macro bodies stay well under WoW's 255-character limit across worst-case options.
   - Check UI frame heights and anchor alignments across relevant class/race combinations.

4. **Test and sync**
   - Add regression tests for any latent bug fix or cache-invalidation behavior.
   - Run the project's full standalone Lua test suite across all supported class/race variants (check `AGENTS.md` or `tests/`), plus `wow-ui-sim` when functional files changed.
   - **Do not copy to `Interface/AddOns` if any test fails.**
   - Once all checks pass: if `_forever_/Interface/AddOns/<AddonName>` is already linked to the repo (`tools/link.sh` / `tools/link.ps1`), no copy is needed; if unlinked, sync only the addon's distributable files. Always state whether `/reload` is enough or a full game restart is required (required for `.toc`, texture/image assets, or brand-new addon folders).

## 4. Report

Keep the final report short and plain:
- **Architecture / DRY / dead-code cleanups**
- **Latent bugs caught and fixed**
- **Verification and sync status** (tests run, global audit, local slot count, live WoW sync status, and whether `/reload` or restart is needed)
- **Manual tests for you to verify** (specific checks the automated or mock tests cannot prove: exact in-game actions/scenarios for WoW addons, or live UI, external APIs, permissions, and runtime edge cases for other projects)
- **Optional follow-ups** (larger structural ideas left undone on purpose, plus a pointer to `/optimize` if performance hotspots were spotted)
