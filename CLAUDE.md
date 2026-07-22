# CLAUDE.md — FlowLink (FS25 Mod)

Guidance for AI/dev sessions working on this repo. Read this first.

## What this is
FlowLink is a Farming Simulator 25 (GIANTS Engine 10, `descVersion="107"`) logistics mod.
It lets the player configure, per building output, a **mode** (Hold/Distribute/Sell/Store) and
an optional **pinned target**; each in-game hour goods auto-flow by **demand + proximity**.
Hybrid model inspired by *Distribution Redux*; own full-screen `TabbedMenu` UI à la Courseplay.

Language: **UI + comments in German**, code identifiers in English. User is German-speaking.

## Architecture

**Global script** (no placeable specialization) loaded via `<extraSourceFiles>`. It reads/writes
placeables' storages at runtime, so it works with base-game AND modded buildings without touching them.

### Data model
- **`FlowSettings`** — global settings: `feePerLiter`, `defaultRatePerHour`. Saved.
- **`FlowOutput`** — config for ONE building output, keyed `nodeUniqueId|fillTypeName`:
  `mode` (hold/distribute/sell/store), `targetUniqueId` (pin), `ratePerHour`. Saved when non-default.
- **`FlowNetwork`** — holds `outputs` map (key→FlowOutput) + `settings`. Does the hourly `tick()`,
  save/load to `<savegameDir>/FlowLink.xml` (hooked via `FSCareerMissionInfo.saveToXMLFile`).
- **`FlowStats`** — accumulator on `network.stats`, fed server-side from the tick
  (`recordMoved/Sold/Discarded/Fee/WaterCost` + `onTickEnd`). Per-fillType lifetime buckets,
  global totals, a 24h `hourly` ring + 7-day `daily` ring. Saved under `flowLink.stats`
  (setFloat/setInt/setString). Drives the Statistik tab; diagnose with `flowLinkStats`
  (reset: `flowLinkStatsReset`). perNode is runtime-only (not persisted).
- **`FlowNode`** — runtime adapter over ONE placeable, unifying the very different storage APIs
  (production / silo / husbandry / object-storage). Rebuilt every tick from
  `g_currentMission.placeableSystem.placeables`. Key methods:
  `getOutputs/getInputs`, `getOutputLevel/getInputFreeCapacity`, `extract/inject`, `getPosition`,
  `getFarmId`, `getName`, `getIconFilename`, `getSummary`.

### Tick (server-authoritative, hourly via `MessageType.HOUR_CHANGED`)
For each configured output: HOLD→nothing; SELL→`ProductionPoint` DIRECT_SELL (productions only);
DISTRIBUTE/STORE→cap by `ratePerHour`, find targets (pinned OR nearest consumers that
`supportsInput` + have free capacity; STORE=silos only), sorted by distance, then transfer
(extract→inject, overflow back to source, charge `MoneyType.TRANSFER` fee). See `FLOWCHART.md`.

### GUI — own full-screen TabbedMenu (hotkey O)
- **`FlowLinkMenu`** (`Class(_, TabbedMenu)`) + `FlowLinkMenu.xml` (container: Paging + 4
  FrameReferences + fs25_tabList header + buttonBox). Opened via `MessageType.GUI_FLOWLINK_OPEN`
  published by a `PlayerInputComponent.registerActionEvents` wrap (action `FL_MENU` = KEY_o).
- **`FlowLinkNetworkFrame`** (`Class(_, TabbedMenuFrameElement)`) — the master-detail page,
  loaded 3× from 3 SEPARATE XMLs (`FlowLinkPageProduction/Silo/Husbandry.xml`) with UNIQUE root
  names. Left `SmoothList` (buildings of the page's type) + right `SmoothList` (outputs w/
  mode+target+rate). Bottom menu buttons cycle Modus/Ziel/Menge-h.
- **`FlowLinkStatsFrame`** + `FlowLinkPageStats.xml` — Statistik page (before Settings). Left
  `SmoothList` of goods by throughput with an INLINE BAR (a `Bitmap name="bar"` resized per row via
  `bar:setSize(share*cachedMaxW, h)` + `setImageFilename(gui/flowlink_bar.dds)` + `setImageColor`);
  right = STATIC panel: KPI column (totals/net/selected-good) + a 24h THROUGHPUT BAR-GRAPH =
  `BoxLayout` (`flowDirection=horizontal alignmentY=bottom`) of 24 static `<Bitmap>` bars whose
  heights are set in `updateGraph` (`bar:setSize(w, share*maxH)` + `sparkBox:invalidateLayout()`);
  no 2nd list → list-safe. Reads `network.stats`.
  **List-cell width trap:** the `fs25_pricesProductListItem` cell is NARROWER than the list; a
  right-aligned value or a bar extending to the cell's right edge gets CLIPPED (same "rechte
  value-Spalte schneidet ab" lesson). Fix: lay name + value + bar all within ~450px, nothing at the
  far-right edge. Custom-drawn graphs belong in your OWN full-width panel, not a list cell.
- **`FlowLinkSettingsFrame`** + `FlowLinkPageSettings.xml` — native `MultiTextOption`
  `< value >` widgets (fee, default rate) in a `ScrollingLayout`.

## File map
```
modDesc.xml, icon_FlowLink.dds, FLOWCHART.md
scripts/  FlowSettings, FlowOutput, FlowStats, FlowNode, FlowNetwork, FlowLinkMain (entry, console cmds, hotkey, save)
scripts/gui/  FlowLinkMenu.{lua,xml}, FlowLinkNetworkFrame.lua, FlowLinkStatsFrame.lua, FlowLinkPage{Production,Silo,Husbandry,Stats,Settings}.xml, FlowLinkSettingsFrame.lua
gui/  flowlink_{icon,production,silo,animals,stats,settings}.dds (tab icons), flowlink_bar.dds (white pixel for stat bars)
translations/  translation_{de,en}.xml   ← add every l10n key here
_fs25api/, _fs25scripts/, _ref/  ← LOCAL reference clones, gitignored, NOT part of mod
```

## CRITICAL learnings (hard-won — don't re-break these)
- **Multi-page TabbedMenu:** each page needs its OWN xml file with a UNIQUE `<GUI name="…">`
  root name (g_gui registers frames by root name; sharing one xml for 3 pages COLLIDES →
  intermittent "attempt to call missing method 'initialize'"). Also give each page xml UNIQUE
  custom profile names, or duplicate-profile issues. Set `page.fixedType` on the BOUND instance
  in `FlowLinkMenu:initializePages` — NOT before loadGui (custom fields don't survive load).
- **SmoothList selection:** there is NO `onSelectionChanged` XML attribute. Use the DELEGATE:
  `frame:onListSelectionChanged(list, section, index)` (set `list:setDataSource(self)` +
  `setDelegate(self)`; branch on `list == self.buildingList`). Refresh page content on
  `FlowLinkMenu:onPageChange` (onFrameOpen doesn't fire on tab switch).
- **Native sub-category tab BUTTONS** (`fs25_subCategorySelectorTabbedBox` + buttons) caused a
  `TextElement` stack overflow — AVOID; use top plain buttons or bottom menu buttons instead.
- **A 3-COLUMN rewrite (adding a 3rd `SmoothList` "targetList" + full-width bottom panel + extra
  header Texts) ALSO triggered the `TextElement.lua:998` / `GuiElement.lua:1198` mouseEvent stack
  overflow** (runaway Lua memory 670 MB, empty lists, "Error: Running LUA method 'mouseEvent'"). The
  2-column + bottom detail-panel layout is safe; the 3-list/full-width-overlap structure is NOT.
  For multi-target selection, prefer REUSING the existing left buildingList as a checklist via a
  toggle mode over adding a 3rd list. Working baseline = commit 62c22d0. Detail panel = `< >`
  MultiTextOptions (id modeOption/rateOption/splitOption) in `flDetailPanel*`, wired in
  `FlowLinkNetworkFrame:setupDetailPanel/refreshDetailPanel/onModeOption/onRateOption/onSplitOption`.
- **Tab icons:** `addPageTab(page, iconFile, GuiUtils.getUVs({0,0,1024,1024}))` — getUVs is
  relative to 1024, so `{0,0,256,256}` shows only the top-left quarter (blank).
- **Settings rows:** tint the `fs25_multiTextOptionContainer` bg via `setImageColor(1, …grey
  preset…)` else you get a glaring white box. Put settings in a `fs25_subCategorySelectorTabbedContainer`
  to sit below the separator line and be full width.
- **Object storage (bales/pallets):** `spec_objectStorage.storedObjects` are abstract wrappers;
  fill data is NESTED: `obj.baleAttributes.fillType` / `.fillLevel` (pallets: `palletAttributes`
  or `fillUnits`). Remove WITHOUT spawning (server): `table.remove(spec.storedObjects,i)` +
  `spec.numStoredObjects=#…` + `obj:delete()` + `setObjectStorageObjectInfosDirty()`. Objects are
  ATOMIC — only remove a whole bale if it fits the target's free capacity.
- **Husbandry:** OUTPUTS (milk/liquidManure/manure) via `spec_husbandryMilk/LiquidManure/Straw.outputFillType`
  + `getHusbandryFillLevel`/`removeHusbandryFillLevel`. FOOD input via `spec_husbandryFood`
  (`addFood`/`getFreeFoodCapacity`). STRAW-bedding + WATER inputs via `spec_husbandryStraw.inputFillType`
  / `spec_husbandryWater` + `addHusbandryFillLevelFromTool`/`getHusbandryFreeCapacity` (shared storage).
- **Husbandry PALLET outputs (Wolle/Eier/Honig)** are NOT storage fill levels — they spawn as
  PHYSICAL pallet vehicles that end up FREE-STANDING in the barn (the spawner's `spec.pallets`/
  `fillLevels` only track pallets still on the spawner trigger; once they roll off, the barn reports
  0 but the pallets remain). So DON'T read `spec_husbandryPallets.fillLevels` — instead detect the
  building via `spec_husbandryPallets.fillTypes` (which types it can produce) and then SCAN THE WORLD:
  iterate `g_currentMission.vehicleSystem.vehicles`, keep `v.spec_pallet ~= nil` whose
  `v:getFillUnitFillType(v.spec_pallet.fillUnitIndex) == ft`, owned by (or 0/nil) the farm, within
  `PALLET_PICKUP_RADIUS` (~45m) of the building. Read = sum `getFillUnitFillLevel`; extract (server) =
  drain partial via `v:addFillUnitFillLevel(farmId, fu, -take, ft, ToolType.UNDEFINED)` + `v:delete()`
  emptied ones. Pallets support PARTIAL fill (unlike bales). See `FlowNode:forEachNearbyPallet`.
  Honey (bees) uses a separate `spec_beehivePalletSpawner`, not yet integrated.
  GENERALISED: this nearby-pallet scan runs for `FlowNode:usesNearbyPallets()` = husbandryPallets OR
  hasProduction — because PRODUCTIONS with a `<palletSpawner>` also drop their output as free-standing
  pallets (e.g. HofBergmann Wollballenpresse → SHEEPWOOL_CLEANED woolBundle pallets that stand around,
  production storage reads 0). NOTE the pressed wool actually ends up in the building's
  `spec_objectStorage` (abstract wrappers, `getObjectStorageLevels` reads it fine — e.g.
  `SHEEPWOOL_CLEANED=2500`), NOT as free-standing vehicles. So SELL on such a production does native
  DIRECT_SELL for the storage part AND `sellAtMarket(node:extractPhysical(...))` where
  `extractPhysical` = free-standing pallets + `extractFromObjectStorage` (the two "physical" output
  sinks native sell can't reach); `getPhysicalLevel` mirrors it. DISTRIBUTE/DISCARD already work via
  `node:extract` (includes objectStorage). Diagnose with `flowLinkPallets` (no arg: world pallets +
  every building's objectStorage contents).
- **ProductionPoint fill types:** read the authoritative runtime SETS `pp.inputFillTypeIds` /
  `pp.outputFillTypeIds` ({[ftIndex]=true}, maintained by Engine for ProductionChainManager/HUD).
  Fallback to recipe defs `pp.productions[].inputs/outputs[].type` only if the sets are empty.
- **Mod productions that subclass ProductionPoint** (e.g. `FS25_HofBergmann`'s
  `spec_extendedProductionPoint` → `ExtendedProductionPoint = Class(_, ProductionPoint)`): the
  `.productionPoint` is a real ProductionPoint subclass with the SAME `.storage`, `.inputFillTypeIds`,
  `.outputFillTypeIds`, `setOutputDistributionMode`. Integrate by making `FlowNode:getProductionPoint()`
  fall back to `spec_extendedProductionPoint.productionPoint` and setting `hasProduction` when it
  exists — everything else (read/inject/native-sell) then works unchanged. To find the spec of an
  unknown building: `flowLinkDump` (no arg) lists a SPEC-ÜBERSICHT of your farm marking
  non-supported specs; then extract that mod's Lua from its zip in the mods folder into `_ref/`.
- **`spec_factory` (many MODDED-MAP "productions" are Factories, NOT ProductionPoints!):** has its
  own `spec_factory.storage` (a `Storage`) + `placeable.inputFillTypeIdsArray` /
  `outputFillTypeIdsArray` (ARRAYS on the placeable, not the spec). Integrated exactly like a
  production: inject/extract via `storage:getFillLevel/getFreeCapacity/setFillLevel`. Detect via
  `spec_factory.storage ~= nil`; show under Produktionen. Diagnose the map with `flowLinkScan`
  (categorises ALL placeables by spec + ownership) — base game often has only 1-2 real
  ProductionPoints; the rest are Factories / SellingStations. SellingStation/BuyingStation are
  NOT yet integrated (would need the sell/unload API, not a plain Storage).
- **Auto-run fed productions:** FlowLink only MOVES goods; the game runs the productions. So a fed
  production (e.g. HofBergmann Waschmaschine) won't process unless it's ENABLED and has all inputs
  (washing needs WATER). FlowLink therefore auto-enables + auto-waters every production that is
  configured in a FlowLink chain: `tick()` pre-pass over `self.outputs` calls
  `node:ensureProductionsActive()` (`pp:setProductionState(prod.id, true)` for each) +
  `autoSupplyWater` (fills the WATER input via `node:supplyWater()`, charged at
  `economyManager:getPricePerLiter(FillType.WATER)`); `transfer()` also does this for the delivery
  target. Diagnose stuck chains with `flowLinkFind <fillTypeText>` (shows who HAS / NIMMT a fill type).
  ORDER MATTERS: supply water BEFORE `ensureProductionsActive()` — HofBergmann's
  `ExtendedProductionPoint:setProductionState(id,true)` early-returns "materialsMissing" (WITHOUT
  enabling) if any input — incl. WATER — is below one update-cycle's need at call time. Its `autoOff`
  productions also auto-disable when materials run out, so FlowLink re-enables every tick. Only
  productions with a configured FlowLink output are kept running by the tick pre-pass → chain EVERY
  stage's output (Waschmaschine CLEANEDWET→Trockner, …), not just the barn.
- **Ownership quirk:** modded maps can assign map/village buildings to the player farm
  (`getOwnerFarmId()==1`), e.g. HofBergmann's ~20 "Güllegrube (Dorfbewohner)" LIQUIDMANURE pits — so
  the farm filter can't exclude them. Solution = a persisted **ignore list** (`FlowNetwork.ignoredNodes`
  = uniqueId→name, saved in FlowLink.xml under `.ignored.node`). `buildNodeMap(includeIgnored)` — the
  DEFAULT (no arg) excludes ignored, so tick + targets never touch them; the GUI passes `true` and
  filters by a **view switcher** (`frame.showHiddenView`): the left column header is a clickable
  `<Button profile="emptyPanel" id="viewButton" onClick="onToggleHiddenView">` (name="label" Text
  child, per page XML) toggling active-only ↔ ignored-only. MENU_ACTIVATE bottom button = per-building
  toggle Ausblenden↔Einblenden (`flowlink_ignoreBuilding`/`_showBuilding`). Console:
  `flowLinkIgnoreName <substr>` (bulk) / `flowLinkIgnore <idx>` / `flowLinkUnignore <substr|all>` /
  `flowLinkIgnored`. NOTE: only usable menu InputActions are ACCEPT/EXTRA_1/EXTRA_2/ACTIVATE —
  MENU_CANCEL quits to main menu (`TabbedMenu:onClickCancel`), PAGE_PREV/NEXT drive the tabs.
- **DISCARD mode** (`FlowOutput.MODE_DISCARD` = "discard", l10n `flowlink_mode_discard`): extract +
  delete, no money, no sell point needed — for goods with no market value (e.g. WASTEWATER). Needed
  because SELL on a PRODUCTION uses native DIRECT_SELL which silently backs up for fill types that
  have no selling station. `processOutput` handles it before the sell branch.
- **Icons — the `.png`/`.dds` trap:** `storeItem.imageFilename` (and fill-type `hudOverlayFilename`)
  are often declared as `.png` but only the `.dds` exists on disk — the engine loads the `.dds`
  automatically, but `fileExists("...png")` returns FALSE. So DON'T naively `fileExists`-guard icons
  (it hides valid ones — broke all fill-type/goods icons once). `FlowNode:getIconFilename`: return the
  path if `fileExists`, ELSE retry with the extension swapped to `.dds`, ELSE nil (only then truly
  missing → `FlowLinkNetworkFrame:getFallbackIcon` category icon). Fill-type icons need NO guard at
  all (always valid). Only genuinely-absent files (HofBergmann `icon_gardenComposter.dds`) hit the
  fallback. Diagnose with `flowLinkIcons` (dumps name/exists/path per building).
- **FlowLink.xml persistence uses `setString`/`getString`, NOT `setValue`/`getValue`** — the latter
  need a registered XML schema (FlowLink has none) and silently no-op. (Cost us the ignore-list save.)
- No `Storage:addFillLevel` — add via `setFillLevel(getFillLevel()+d, ft)`.
- UTF-8 umlauts (ä/ö/ü) in Lua strings/comments AND l10n `<text>` values work fine (proven). But
  other non-ASCII glyphs in **l10n values** can silently drop the whole entry → `getText` then shows
  "MISSING 'KEY'" in-game (hit with `»` U+00BB in a view-switcher label). Stick to ASCII punctuation
  in translation values (use `&gt;&gt;` for `>>`); umlauts are the only safe non-ASCII.

## Icons
- All `.dds` icons are 256×256 **DXT5** (compressed → no "raw format" warning). Regenerate via
  `./.iconvenv/Scripts/python.exe tools/make_icons.py` (Pillow in gitignored `.iconvenv/`).
  Tab icons = WHITE silhouette on transparent (engine tints them); `icon_FlowLink.dds` = colored
  logo. Pillow saves DXT5 via `img.save(path, format="DDS", pixel_format="DXT5")`.

## Dev workflow
- Junction the folder into the mods dir as `FS25_FlowLink` (see README). Game exe: **non-Steam, on
  `F:\Farming Simulator 2025\FarmingSimulator2025.exe`**; launch with `-cheats`.
- **User's paths (OneDrive-redirected):** mods + log at
  `C:\Users\Jonas\OneDrive\Dokumente\My Games\FarmingSimulator2025\` (log.txt, mods\).
- **XML and Lua changes require a full game RESTART** (extraSourceFiles are sourced at load;
  GUI xml is parsed at load). No hot reload.
- Debug: console `~`; `flowLink*` commands; watch `log.txt` (grep `FlowLink`/`Error`/`Warning`/`LUA`).
- Can't test the GUI myself — rely on the user's screenshots + log.txt. Wrap GUI setup in `pcall`
  so a GUI error never breaks the core mod/tick.

## Reference repos (mine these for patterns)
- `MyGameSteamOfficial/fs25-lua-api` — base-game script dump (full bodies). Cloned at `_fs25api/`.
- `Courseplay/Courseplay_FS25` — own TabbedMenu + native settings widgets pattern.
- `scfmod/FS25_TerraFarm`, `Ozz-Modding/FS25_GarageMenu` — menu-page/list patterns.
- `Bones50/FS25-Distribution-Redux` — the UX model.

## Open items (see README Roadmap)
STILL OPEN: MP events (untested); help tab + gaze shortcut; inline per-row `< value >` widgets;
multi-target distribution (point one output at 2+ targets).
- **Release debug gating DONE:** `FlowLinkMain.DEBUG` (default false) gates the dev diagnostic
  console commands (registerDebugConsoleCommands) + the `FLOWLINK_TICK` prints (debugTick is only set
  by flowLinkTick when DEBUG). Toggle at runtime with `flowLinkDebug`. Operational commands
  (nodes/list/mode/pin/tick/ignore*) stay always-on. All `print()` live inside DEBUG-only commands.

- **DONE:** Manure heap (`spec_manureHeap.manureHeap`) — it's a `Storage` subclass, integrated
  exactly like silos (`getFillLevel`/`setFillLevel`/`getFreeCapacity`, fill type MANURE), source+target.
- **NOT feasible:** Bunker silo (`spec_bunkerSilo.bunkerSilo`) is NOT a Storage — it's a
  DensityMapHeight area heap; `fillLevel` is recomputed every tick from the density map, so any
  `setFillLevel` is overwritten. Read-only only. Intentionally not integrated.
