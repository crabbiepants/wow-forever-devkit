# WoW Forever / Lua 5.1 Performance Patterns Reference

Evidence-backed optimization catalog synthesized from real WoW Forever addons (Formwise, FishingCompanion, OneMoreQuest, Canteen, GearSetter, RecipeCompare, DruidKeys) and authoritative Lua 5.1 / WoW engine references.

---

## 1. What Worked (Proven High-Impact Patterns)

### Startup, Idle Memory & Lazy Construction
- **Lazy UI, options, and heavy tabs:** Create lightweight hidden containers at login and populate widgets, `LibSharedMedia` choice lists, and heavy tabs on first `OnShow` (Formwise `Options.lua`: login dropped from 513 -> 259 frames and 828.76 KB -> 408.36 KB; FishingCompanion deferred `Panel.Build()`, `buildCustomPage`, and lazy `MapCard`; Canteen deferred `buildWindow`, `buildOrderPanel`, and Tab 3 `buildItems`; DruidKeys deferred `buildWindow`).
- **Skip unshipped or disabled feature widgets at startup:** Do not construct frames, overlays, or pools for features that are disabled or irrelevant to the player's class/race (Formwise skips `finisher*`, `marks`, and `poisedBand` until enabled; FishingCompanion defers `Pad.InitializeController()` unless `padMode` is on; OneMoreQuest defers `GamepadMap` until gamepad UI is active).
- **DB `passThrough` + frame-scoped transient scratch caches:** When running bulk database scans (e.g., building an availability index or gathering-spot slice), wrap the scan in a `passThrough` mode so long-lived caches do not retain thousands of bulk-scan entries. Pair it with a frame-scoped transient scratch cache to deduplicate repeated reads inside the pass, then drop to 0 retained on exit (OneMoreQuest `Data/Database.lua`).
- **Static data packing:** Replace thousands of tiny `{ a, b }` sub-tables with packed integers (e.g., `skillLine * 1000 + minSkill`) or packed grid cell keys to cut baseline Lua heap size and GC traversal cost (OneMoreQuest `Data/CraftedItems.lua`, `Compose.lua`).
- **Early-exit non-active locale files:** Guard non-default locale files with an early `if GetLocale() ~= "xxXX" then return end` (or `Locale.shouldLoad`) at the top of the file so unused locale tables stay empty at runtime (OneMoreQuest `Locales/Korean*.lua`).

### Events, Timers, `OnUpdate` & Animations
- **Filter unit events in C with `RegisterUnitEvent`:** Always use `frame:RegisterUnitEvent("UNIT_*", "player")` (or `"target"`) instead of `RegisterEvent("UNIT_*")` so the C++ client filters raid/party/nameplate noise before Lua dispatch.
- **Dynamic optional event gating + one-shot cleanup:** Register optional events (`UNIT_AURA`, `NAME_PLATE_UNIT_ADDED/REMOVED`, `COMBO_TARGET_CHANGED`, `PLAYER_UPDATE_RESTING`, `GET_ITEM_INFO_RECEIVED`, `CHAT_MSG_ADDON`) only while the feature or state needs them (Formwise `SyncEvents`, Canteen `syncOptionalEvents`, GearSetter `pendingItemLoads` / `UpgradeAlert`, OneMoreQuest `Party/Comms` while grouped). Unregister one-shot startup events (`ADDON_LOADED`, `PLAYER_LOGIN`) after init.
- **Pre-indexed module/event dispatch:** In multi-module addons, build `eventModules[event]` and `tickModules` lists at registration time instead of iterating every module on every tick or event (OneMoreQuest `Core/Core.lua`).
- **Zero-closure event coalescing:** Collapse bursty events (`BAG_UPDATE`, `QUEST_LOG_UPDATE`, `SPELLS_CHANGED`, `MERCHANT_UPDATE`) using a boolean dirty flag and a single module-level callback passed to `C_Timer.After(0, flushFn)` (or short debounce timer) instead of allocating a new anonymous closure per event (Formwise `_anchorSyncFn`, OneMoreQuest `queueLogCheck`, RecipeCompare `scheduleRescan` with `MAX_RESCAN_RETRIES`).
- **Detach `OnUpdate` and sleep idle watchers:** Call `SetScript("OnUpdate", nil)` or `:Hide()` the driver frame the moment an animation, drag, or hover ends (FishingCompanion `Overlay.lua`, `MapCard.lua`, `Pad.SyncWatch`; Canteen drag ghost; OneMoreQuest `MapHover` and `TrackerFrame`).
- **Self-stopping and adaptive tickers:** Run fast tickers (e.g., 0.1s) only while a value is actively changing and self-cancel at cap/idle; slow background sync tickers when idle (Formwise: idle CPU dropped 1.05 ms -> 0.01 ms/s, alloc 8.51 KB -> 0.04 KB/s, widget calls 3,815 -> 7/s). Always cancel and `nil` `C_Timer.NewTimer`/`NewTicker` handles when replaced or hidden.
- **Native `AnimationGroup` over `OnUpdate`:** Offload pulses, flashes, and fades to Blizzard's C++ `AnimationGroup` and stop it when hidden or below threshold (Formwise `Combo.lua`, Canteen `pulseBuffs`/`shining`, OneMoreQuest `TrackerFrame`).

### Widget & Layout Hot Paths
- **`ClearAllPoints()` on hide for pooled/dynamic widgets:** Resetters for pooled frames, rows, bands, and textures should call `:Hide()` and `:ClearAllPoints()` so unused widgets do not linger in Blizzard's layout dependency graph (OneMoreQuest `TrackerFrame`, `UI/Widgets.lua`). Hide with `:Hide()` / `:SetShown(false)`, never `SetAlpha(0)`.
- **Value-change guards and split restyle vs. relayout:** Cache last plain values on bars/rows and skip redundant C-side widget calls (`SetMinMaxValues`, `SetText`, `SetPoint`, `SetColorTexture`). Separate full restyling (`Relayout(true)` on settings change) from lightweight visibility/position updates (`Relayout(false)` on shapeshift: Formwise dropped 1,194 -> 138 widget calls/shift and 0.35 ms -> 0.06 ms).
- **`fillCanvas` sliding & `noMeasure` fixed labels:** Lay out static world-space patches on a movable canvas so movement slides with 0 widget calls per step; skip `GetStringWidth` measurement on fixed-width single-line labels (OneMoreQuest `MinimapAreas`, `Widgets.Canvas`).
- **Skip hidden UI refreshes:** Return early in `Options.Refresh()` / `Panel.Refresh()` when the window or page is hidden (Formwise `Options.lua`, FishingCompanion `Panel.lua`, GearSetter `RefreshSingleSpecRow`).

### Algorithmic, Table & String Hygiene (Lua 5.1)
- **Fast-reject items via `C_Item.GetItemInfoInstant`:** Filter out irrelevant item classes/slots in O(1) before calling `GetItemInfo`, `C_TooltipInfo`, or allocating item tables (Canteen `describe`, GearSetter `Scanner.ParseItem`, RecipeCompare `isRecipeItem`).
- **Reverse indexes & single-pass bucketing:** Pre-build `npcQuests`, `byBagSlot`, and `BASE_SPECS_BY_KEY` maps for O(1) lookups; bucket items into categories in a single pass rather than running repeated `O(n^2)` scans or copying lists per category (Canteen `makePlan`/`findLow`, GearSetter `BuildSlotCandidates`, OneMoreQuest `UnitTooltip`).
- **Memoize expensive API lookups cleanly:** Cache `C_Traits` `(configID, nodeID)` (Formwise `DetectFurorRank`: ~100+ -> <=5 trait calls), `UnitClass("player")`, `catFormSlot`, and `GetSpellInfo` results, invalidating unconditionally on talent/spell/form change events.
- **Bounded `wipe()` vs. discarding spiky tables:** Reuse small, bounded hot-path scratch tables in place (`wipe(t)` or `for k in pairs(t) do t[k] = nil end`), and update cached records in place (`anchorRects` with `{ __mode = "k" }`). Let unbounded/spiky tables be garbage collected so peak capacity is not pinned forever.
- **Zero-alloc hot loops:** Hoist constant tables (`ROUNDED_CORNERS`), unroll tiny 2-to-4 element `ipairs({ a, b })` loops, prefer `t[#t + 1] = v` over `table.insert`, numeric `for i = 1, #t` over `ipairs`, `FontString:SetFormattedText(fmt, ...)` over `SetText(string.format(...))`, plain `string.find(s, lit, 1, true)` for literals, and `table.concat` for iterative string building. Never call `select(i, ...)` inside a loop over large varargs (`O(n^2)` in Lua 5.1); `select("#", ...)` is `O(1)`.
- **Live profiling:** Use `C_AddOnProfiler` (`GetAddOnMetric` / `GetOverallMetric`) for in-game frame-time profiling, `debugprofilestop()` for sub-ms micro-benchmarks, `collectgarbage("count")` for allocation deltas, and optional lightweight hit counters (like Formwise's `/fw perf [sec]`).

---

## 2. What Didn't Work, Regressions & Myths to Avoid

- **Skipping stationary `Here.hasChanged()` / `IsInsideQuestBlob` checks:** Skipping quest-blob checks when player coordinates have not moved breaks blob entry/exit updates while standing still (caught in OneMoreQuest `TrackerFrame.lua`).
- **Relying solely on `Minimap:OnEnter` to wake hover watchers:** Third-party minimap addons can replace or strip `Minimap`'s `OnEnter` script, stranding a sleeping watcher forever. Always provide a fallback wake path (OneMoreQuest `MapHover.lua`).
- **Parenting helper frames directly to `WorldMapFrame`:** Can cause Blizzard's gamepad navigation to traverse the hidden/helper frame and break controller support. Parent to `UIParent` and gate via `OnShow`/`OnHide` hooks instead (OneMoreQuest `GamepadMap.lua`).
- **Closure-wrapped locale files do NOT free Lua 5.1 bytecode string constants:** An early `if not shouldLoad() then return end` avoids allocating the runtime Lua table, but string constants inside that `.lua` chunk are still compiled into the chunk's constant pool when loaded. True memory savings for unused locales require `LoadOnDemand: 1` or not loading the file at all.
- **`do ... end` blocks free local slots, not CPU:** Wrapping subsystems in `do ... end` keeps chunk-level locals under Lua 5.1's hard 200-local cap (critical for large single-file addons like Canteen), but does not make upvalue access faster. Report it honestly as local-budget hygiene, not a speed win.
- **Premature global-to-local caching on cold paths:** Hoisting `local pairs = pairs` across cold init/event handlers hurts readability, risks capturing nil/stale globals before load order completes, and yields ~0% speedup outside tight per-frame loops.
- **Calling `collectgarbage("collect")` from addons:** Forces a stop-the-world GC pause that causes raid/combat stutters and fights WoW's incremental collector. Reduce allocation rate instead.
- **Over-pooling unbounded tables:** Lua 5.1 tables never shrink their internal array/hash allocations after a high-water mark. Pooling spiky tables permanently pins peak memory and risks leaking strong references to frames or closures.
- **Polling `UpdateAddOnMemoryUsage()`:** Triggers an expensive synchronous heap scan across all addons and causes frame hitches itself. Steady-state RAM rarely causes lag; CPU spikes and GC churn do.
- **PCRE syntax in Lua 5.1 patterns:** `(?:...)`, lookaheads, and `|` alternations do not exist in Lua patterns and silently fail to match (caught in GearSetter `Scanner.lua`).
- **O(1) cap subtraction on set-bonus items:** Subtracting an item's stats incrementally is invalid when the item participates in a set bonus that grants hit/expertise/cap thresholds; detect `setKey` and fall back to a full recompute (GearSetter `7ecef8d`).
- **Poisoning item/spell caches before async data loads:** If `IsItemDataCachedByID(id)` or `IsSpellDataCached(spell)` is false, or a tooltip is incomplete (`#lines <= 2` / "Retrieving item information"), return `nil` and request load with a capped retry count. Never cache `false` for an unloaded item, and use an explicit `NONE` sentinel if caching legitimate `nil` results to prevent infinite re-query loops (Canteen, RecipeCompare, OneMoreQuest).
- **Forgetting resync/invalidation hooks:** Caching layout/font state or dynamically unregistering events introduces stale-state bugs unless settings toggles explicitly invalidate caches (Formwise `Bars.InvalidateSpark`) and resync state on re-enable (Canteen `syncResting()` when re-registering `PLAYER_UPDATE_RESTING`).
- **Secret values & combat lockdown during perf refactors:** Value-equality skip caches and arithmetic/table-key optimizations must guard with `issecretvalue` (`samePlain`), and deferred layout/open paths must guard with `InCombatLockdown()`.

---

## 3. Worth Trying (Behavior-Affecting Tradeoffs for Track B)

Present these in Phase 5's **Tradeoff Decisions** table whenever applicable, never auto-applying them:

1. **Deferring eager UI, log, or map warmups to first open:** Cuts login CPU, memory, and frame count by ~40-50% at the cost of a brief one-time hitch when the player first opens that window or map.
2. **Coarser idle polling / self-stopping tickers:** Moving background sync from 0.2s -> 1.0s (or 0.5s only when idle-hide is on) or 5s for slow checks slashes idle CPU/GC ~95-99% with a 0.5-1s worst-case delay on non-event state sync.
3. **`LoadOnDemand: 1` companion modules or `/reload` locale switching:** Splitting heavy options UI, atlases, or non-active locales into LoD modules (or requiring `/reload` on language switch) cuts baseline GC graph size and bytecode constants permanently.
4. **Hiding out-of-bag / inactive rows from UI lists:** Keeping skipped/historical items in SavedVariables while only rendering currently carried or active rows eliminates `GetItemNameByID` lookups, sorting, and row allocations (tradeoff: uncarried items are not shown until looted again).
5. **Gating diagnostic/taint scanners behind debug or feature flags:** Avoids periodic background table walks during normal play (tradeoff: diagnostics only run when opted in or when the relevant UI mode is active).
6. **Vendor off-spec solver opt-out:** Skipping `SolveBestSet` protection for unsaved off-specs when the player opts out reduces vendor-open CPU spikes (tradeoff: less automatic bulk-sell protection for off-spec gear).
7. **Scoping tooltip comparisons to saved/linked sets:** Limiting hover comparisons to active/saved sets instead of all class specs cuts tooltip-open CPU and allocations (tradeoff: fewer comparison lines on hover).
8. **Throttling high-frequency text updates:** Updating countdown text on 0.1s steps instead of every 60 FPS frame, or session stats/gold-per-hour every 1-5s, cuts `SetText` C-calls and string allocations sharply with minimal visual difference.

---

## 4. Deterministic Lua 5.1 Benchmark Harness Template

Use this pattern to compare `HEAD` vs. working copy with interleaved trials:

```lua
-- Run with: lua5.1 tests/bench_perf.lua (or luajit, which disables JIT below)
if jit and jit.off then jit.off() end

local REPO = "."
local FILES = { "Core.lua" } -- TOC load order

local function loadVersion(fromHead, env)
    local ns = {}
    for _, name in ipairs(FILES) do
        local chunk, err
        if fromHead then
            local p = assert(io.popen('git -C "' .. REPO .. '" show HEAD:' .. name))
            local src = p:read("*a")
            p:close()
            chunk, err = loadstring(src, "HEAD:" .. name)
        else
            chunk, err = loadfile(REPO .. "/" .. name)
        end
        assert(chunk, err)
        setfenv(chunk, env)
        chunk("AddonName", ns)
    end
    return ns
end

local function measureOnce(fromHead, makeEnv, setupFn, workloadFn)
    local h = makeEnv()
    h.ns = loadVersion(fromHead, h.env)
    setupFn(h)
    h.resetCounters()
    collectgarbage("collect")
    collectgarbage("stop")
    local mem0 = collectgarbage("count")
    local t0 = os.clock()
    workloadFn(h)
    local ms = (os.clock() - t0) * 1000
    local kb = collectgarbage("count") - mem0
    collectgarbage("restart")
    return ms, kb, h.widgetCalls, h.apiCalls
end

local function compare(title, trials, makeEnv, setupFn, workloadFn, div)
    div = div or 1
    local bMs, bKb, bW, bA = 0, 0, 0, 0
    local aMs, aKb, aW, aA = 0, 0, 0, 0
    for _ = 1, trials do
        local ms, kb, w, a = measureOnce(true, makeEnv, setupFn, workloadFn)
        bMs, bKb, bW, bA = bMs + ms, bKb + kb, bW + w, bA + a
        ms, kb, w, a = measureOnce(false, makeEnv, setupFn, workloadFn)
        aMs, aKb, aW, aA = aMs + ms, aKb + kb, aW + w, aA + a
    end
    local n = trials * div
    print(string.format("%s:", title))
    print(string.format("  BEFORE: %6.2f ms | %6.2f KB | %6.0f widget | %5.0f API", bMs/n, bKb/n, bW/n, bA/n))
    print(string.format("  AFTER : %6.2f ms | %6.2f KB | %6.0f widget | %5.0f API", aMs/n, aKb/n, aW/n, aA/n))
end
```
