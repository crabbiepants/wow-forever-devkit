---
name: optimize
description: >-
  Deterministic CPU, memory, GC churn, widget/frame count, and startup
  optimization runbook for WoW Forever (Interface 16001, Lua 5.1) addons.
  Runs static perf scanning, separates safe behavior-preserving fixes (Track A)
  from behavior-affecting tradeoffs (Track B), and verifies wins with
  interleaved Lua 5.1 before/after benchmarks. Use when the user invokes
  /optimize or asks to profile, reduce memory/CPU/GC churn, speed up startup,
  or audit addon performance.
---

# Optimize (WoW Forever / Lua 5.1)

Run a deterministic, measurement-driven performance pass on a WoW Forever (`Interface: 16001`, Lua 5.1) addon. Never guess at wins: measure before and after, apply only proven behavior-preserving improvements automatically, and present any UX or behavior tradeoffs in a numbered decision table for explicit approval.

For the full catalog of proven patterns, known regressions/myths, Track B tradeoff ideas, and the Lua 5.1 benchmark harness template, read `references/patterns.md`.

## Boundary with `/code-review`

- Use **`/optimize`** for static perf scanning (`scan-perf.py`), CPU/memory/GC profiling, interleaved Lua 5.1 benchmarking, and Track A / Track B tradeoff analysis.
- Use **`/code-review`** for architecture, DRY/clone cleanup, dead code removal, and latent bug hunting.

## 5-Phase Execution Protocol

### Phase 1: Baseline Profile & Static Scan (Read-Only)

Do not edit files in Phase 1. Gather a reproducible baseline first:

1. **Run the deterministic static perf scanner** against the addon root:
   ```sh
   python3 <skill-dir>/scripts/scan-perf.py <addon-root>
   ```
   Review every finding (`LUA-LOCALS`, `LUA-GLOBAL`, `EVENT-UNIT`, `EVENT-ONESHOT`, `ONUPDATE-ALWAYS`, `TIMER-UNGUARDED`, `ALLOC-THROWAWAY`, `ALLOC-SELECT-LOOP`, `HIDE-ANCHORS`, `LOCALE-GUARD`, `TOOLTIP-FASTREJECT`, `STRING-FORMAT-TEXT`, `EAGER-FRAME`) and record the summary counts.
2. **Capture a runtime baseline** using the repo's existing benchmark/test harness, or create a temporary standalone Lua 5.1 benchmark script following the template in `references/patterns.md`:
   - Call `if jit and jit.off then jit.off() end` when running under LuaJIT so timings reflect WoW's PUC Lua 5.1 interpreter.
   - Measure key workloads (login/reload, idle per second, combat/event bursts, UI open/refresh, and hot loops) using `os.clock()`, `collectgarbage("collect")` -> `collectgarbage("stop")` -> `collectgarbage("count")` delta -> `collectgarbage("restart")`, plus widget and hot WoW API call counters.
   - Check `luac -l -p` main-chunk local slot counts for any large files.
3. **Respect the `OneMoreQuest` simulator exception:**
   - Standard addons use `wow-ui-sim` (`tests/*.lua`) and standalone Lua 5.1 tests.
   - `OneMoreQuest` intentionally retains AddonSim (`bun run test`, `bun addonsim check`, `sim/scenarios/.api-budget.txt`) for its AddonTest integration. Never suggest or apply `wow-ui-sim` migration to `OneMoreQuest`.

### Phase 2: Strict Triage (Track A vs. Track B)

Classify every candidate optimization before editing:

- **Track A (Safe, behavior-preserving):**
  - Zero user-facing UX, visual, SavedVariables, or gameplay behavior change.
  - Order by measured impact: (1) idle CPU/timers/always-on `OnUpdate` and idle memory retention, (2) hot-path CPU, widget calls, and GC churn, (3) startup/login cost and lazy construction of closed UI.
  - Explicitly drop low-value micro-optimizations (e.g., global-to-local caching on cold paths, replacing trivial 2-part `..` outside loops, or refactoring code that has no measurable cost).
- **Track B (Tradeoff / behavior-affecting):**
  - **NEVER auto-apply Track B changes.**
  - Includes anything that changes behavior, responsiveness, visuals, or defaults: lazy first-open hitches on previously pre-warmed UI, coarser idle polling cadences, hiding out-of-bag/inactive rows, requiring `/reload` for locale switches, gating diagnostic scanners, or scoping tooltip/vendor solver coverage.
- **Audit / report-only mode:** If the user asked for `--audit`, "audit only", or "report first", stop after Phase 2 and output the Phase 5 report with all findings classified into Track A and Track B.

### Phase 3: Apply Track A Fixes + Regression Verification

Implement approved Track A fixes cleanly:

1. **Maintain strict Lua 5.1 and WoW Forever invariants:**
   - Stay well under Lua 5.1's 200-local main-chunk cap (use `do ... end` subsystem blocks when needed) and introduce zero unintended `SETGLOBAL` writes.
   - Guard all protected/macro operations with `InCombatLockdown()` and all potentially secret combat values with `issecretvalue` before arithmetic, comparisons, or table-key use.
   - Keep cache invalidation unconditional on state-change events, and resync state cleanly whenever an optional event is dynamically re-registered.
   - Never poison item/spell caches with `false` while async data (`IsItemDataCachedByID` / `IsSpellDataCached`) is still loading.
2. **Add regression tests** for every new cache, invalidation path, event-gating toggle, or timer/OnUpdate lifecycle rule.
3. **Verify everything:**
   - Re-run `python3 <skill-dir>/scripts/scan-perf.py <addon-root>` and confirm targeted findings are resolved with no new regressions.
   - Run `luac -p` (or `luac5.1 -p`) on all modified `.lua` files.
   - Run the full standalone Lua 5.1 test suite and the simulator suite (`wow-ui-sim`, or AddonSim for `OneMoreQuest`). Report explicitly if Docker or a simulator is unavailable; never count a skipped run as passing.

### Phase 4: Before/After Benchmark & Keep/Revert Gate

Prove every Track A edit with numbers:

1. Run **interleaved** before (`git show HEAD:<file>`) vs. after (working copy) trials on the exact Phase 1 workloads (minimum 3 interleaved trials per scenario; report mean values).
2. Compare CPU ms, allocation KB, retained idle KB, frame/object counts, widget calls, and hot WoW API calls.
3. **Keep/Revert gate:** Revert any Track A change that adds complexity for negligible (<2%) or negative measured gain unless it fixes a confirmed static hazard (such as `LUA-LOCALS` headroom, an unbounded memory leak, or an always-on idle `OnUpdate`).
4. Never commit or push unless the user explicitly asks.

### Phase 5: Standardized Report & Tradeoff Decisions

Present a concise, plain-language report with these exact four sections:

1. **Measured Before/After Table**
   | Workload | Metric | Before (`HEAD`) | After | Delta |
   | :--- | :--- | ---: | ---: | ---: |
   Include CPU (ms), GC alloc (KB), retained idle memory or frames (when applicable), widget calls, and hot API calls. Note `scan-perf.py` finding count deltas.

2. **Safe Optimizations Applied (Track A)**
   Bullet list of kept changes with file names, why each mattered, and any reverted non-wins.

3. **Verification & Live Sync Status**
   - Static scan (`scan-perf.py`), `luac -p`, local slot headroom, `SETGLOBAL` audit, standalone Lua 5.1 tests, and simulator tests (`wow-ui-sim` or AddonSim).
   - Live game sync status (linked via `tools/link.sh` / `tools/link.ps1` vs. copied only after all tests pass) and whether `/reload` is enough or a full game restart is required.
   - Specific live WoW Forever checks that mock/Retail simulator runs cannot prove.

4. **Tradeoff Decisions (Track B)**
   Always include this fixed-column table when any Track B opportunities exist so the user can approve specific rows by number (e.g., "apply #1 and #3"):

   | # | Opportunity | Est. Gain (CPU / Mem) | Behavior / UX Impact | Effort | Recommendation |
   | :--- | :--- | :--- | :--- | :--- | :--- |
   | 1 | ... | ... | ... | Low / Med / High | Recommend / Optional / Skip |
