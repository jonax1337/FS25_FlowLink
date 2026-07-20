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
- **`FlowLinkSettingsFrame`** + `FlowLinkPageSettings.xml` — 4th page, native `MultiTextOption`
  `< value >` widgets (fee, default rate) in a `ScrollingLayout`.

## File map
```
modDesc.xml, icon_FlowLink.dds, FLOWCHART.md
scripts/  FlowSettings, FlowOutput, FlowNode, FlowNetwork, FlowLinkMain (entry, console cmds, hotkey, save)
scripts/gui/  FlowLinkMenu.{lua,xml}, FlowLinkNetworkFrame.lua, FlowLinkPage{Production,Silo,Husbandry,Settings}.xml, FlowLinkSettingsFrame.lua
gui/  flowlink_{icon,production,silo,animals,settings}.dds (tab icons)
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
- No `Storage:addFillLevel` — add via `setFillLevel(getFillLevel()+d, ft)`.
- UTF-8 umlauts in Lua strings/comments work fine here (proven).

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
Verify pallet reading vs a real pallet; sell for silos/husbandry; MP events; help tab + gaze
shortcut; compressed DDS icons; inline per-row `< value >` widgets. Remove the `FLOWLINK_*` debug
prints / `flowLinkInspectStorage` before release.

- **DONE:** Manure heap (`spec_manureHeap.manureHeap`) — it's a `Storage` subclass, integrated
  exactly like silos (`getFillLevel`/`setFillLevel`/`getFreeCapacity`, fill type MANURE), source+target.
- **NOT feasible:** Bunker silo (`spec_bunkerSilo.bunkerSilo`) is NOT a Storage — it's a
  DensityMapHeight area heap; `fillLevel` is recomputed every tick from the density map, so any
  `setFillLevel` is overwritten. Read-only only. Intentionally not integrated.
