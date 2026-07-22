--
-- FlowLinkMain
--
-- Einstiegspunkt des Mods. Registriert als Mod-Event-Listener, initialisiert
-- das Netzwerk beim Kartenstart, hängt sich an den Stunden-Wechsel (Verteil-Tick)
-- und ans Speichern, und stellt Entwickler-Konsolen-Befehle bereit.
--
-- Hybrid-Modell: pro Gebäude-Output ein Modus (Hold/Distribute/Sell/Store) und
-- optional ein gepinntes Ziel. Die GUI (eigenes TabbedMenu) folgt in R2.
--

FlowLinkMain = {}

FlowLinkMain.modDirectory = g_currentModDirectory
FlowLinkMain.modName = g_currentModName
FlowLinkMain.SAVE_FILENAME = "FlowLink.xml"

-- ---------------------------------------------------------------------------
-- Lebenszyklus
-- ---------------------------------------------------------------------------

function FlowLinkMain:loadMap(name)
    self.network = FlowNetwork.new()

    local path = self:getSavePath()
    if path ~= nil then
        self.network:loadFromXMLFile(path)
    end

    g_messageCenter:subscribe(MessageType.HOUR_CHANGED, self.onHourChanged, self)

    if FSCareerMissionInfo.saveToXMLFile ~= nil and not FlowLinkMain.saveHooked then
        FSCareerMissionInfo.saveToXMLFile = Utils.appendedFunction(
            FSCareerMissionInfo.saveToXMLFile, FlowLinkMain.onSave)
        FlowLinkMain.saveHooked = true
    end

    self:registerConsoleCommands()
    self:setupGui()

    Logging.info("FlowLink geladen (%d konfigurierte Output(s)).", self.network:countConfigured())
end

-- ---------------------------------------------------------------------------
-- Eigenes Vollbild-Menü (TabbedMenu) + Hotkey
-- ---------------------------------------------------------------------------

function FlowLinkMain:setupGui()
    if FlowLinkMain.guiInitialized then
        return
    end
    if g_gui == nil or FlowLinkMenu == nil then
        return
    end
    local ok, err = pcall(function()
        FlowLinkMenu.setupGui(FlowLinkMain.modDirectory)
    end)
    if ok then
        FlowLinkMain.guiInitialized = true
        FlowLinkMain.hookMenuInput()
        Logging.info("FlowLink: Menü bereit (Hotkey O).")
    else
        Logging.warning("FlowLink: GUI-Setup fehlgeschlagen (%s). Konsole bleibt nutzbar.", tostring(err))
    end
end

-- Callback des Input-Events (Ziel = Klassen-/Modul-Tabelle).
local function flMenuActionCallback(_, _, inputValue)
    if inputValue ~= nil and inputValue <= 0 then
        return
    end
    if MessageType.GUI_FLOWLINK_OPEN ~= nil then
        g_messageCenter:publish(MessageType.GUI_FLOWLINK_OPEN)
    end
end

function FlowLinkMain.hookMenuInput()
    if FlowLinkMain.menuInputHooked then
        return
    end
    if PlayerInputComponent == nil or PlayerInputComponent.registerActionEvents == nil then
        return
    end
    local original = PlayerInputComponent.registerActionEvents
    PlayerInputComponent.registerActionEvents = function(inputComponent, ...)
        original(inputComponent, ...)
        if inputComponent.player ~= nil and inputComponent.player.isOwner then
            g_inputBinding:beginActionEventsModification(PlayerInputComponent.INPUT_CONTEXT_NAME)
            local actionId = InputAction.FL_MENU
            if actionId ~= nil then
                local success, eventId = g_inputBinding:registerActionEvent(
                    actionId, FlowLinkMain, flMenuActionCallback,
                    false, true, false, true, nil, true)
                if success and eventId ~= nil then
                    g_inputBinding:setActionEventTextPriority(eventId, GS_PRIO_NORMAL)
                    g_inputBinding:setActionEventText(eventId, g_i18n:getText("flowlink_openMenu"))
                end
            end
            g_inputBinding:endActionEventsModification()
        end
    end
    FlowLinkMain.menuInputHooked = true
end

function FlowLinkMain:deleteMap()
    g_messageCenter:unsubscribeAll(self)
    self.network = nil
end

function FlowLinkMain:onHourChanged()
    if self.network ~= nil then
        self.network:tick()
    end
end

-- ---------------------------------------------------------------------------
-- Speichern
-- ---------------------------------------------------------------------------

function FlowLinkMain:getSavePath()
    local mission = g_currentMission
    if mission == nil or mission.missionInfo == nil then
        return nil
    end
    local dir = mission.missionInfo.savegameDirectory
    if dir == nil then
        return nil
    end
    return dir .. "/" .. FlowLinkMain.SAVE_FILENAME
end

function FlowLinkMain.onSave()
    local self = FlowLinkMain
    if self.network == nil then
        return
    end
    local path = self:getSavePath()
    if path ~= nil then
        self.network:saveToXMLFile(path)
    end
end

-- ---------------------------------------------------------------------------
-- Entwickler-Konsolen-Befehle (R1-Test; die GUI folgt in R2)
-- ---------------------------------------------------------------------------

-- Dev-Diagnose an/aus. Für Release false: dann werden die Debug-Konsolen-
-- Kommandos NICHT registriert und die Debug-Prints bleiben still. Zum Debuggen
-- auf true setzen (oder zur Laufzeit via flowLinkDebug umschalten).
FlowLinkMain.DEBUG = false

function FlowLinkMain:registerConsoleCommands()
    if FlowLinkMain.consoleRegistered then
        return
    end
    -- Operative Kommandos (immer verfügbar).
    addConsoleCommand("flowLinkNodes", "Listet eigene Gebäude mit Outputs/Inputs.", "consoleNodes", self)
    addConsoleCommand("flowLinkList", "Listet alle konfigurierten Outputs.", "consoleList", self)
    addConsoleCommand("flowLinkMode", "Modus setzen: flowLinkMode <nodeIdx> <fillType> <hold|distribute|sell|store|discard>", "consoleMode", self)
    addConsoleCommand("flowLinkPin", "Ziel(e) pinnen: flowLinkPin <nodeIdx> <fillType> <zielIdx> [zielIdx2] ...", "consolePin", self)
    addConsoleCommand("flowLinkSplit", "Aufteilung setzen: flowLinkSplit <nodeIdx> <fillType> <priority|even>", "consoleSplit", self)
    addConsoleCommand("flowLinkTick", "Löst sofort einen Verteil-Tick aus.", "consoleTick", self)
    addConsoleCommand("flowLinkStats", "Zeigt die FlowLink-Statistik (Summen, Top-Güter, 24h).", "consoleStats", self)
    addConsoleCommand("flowLinkStatsReset", "Setzt die FlowLink-Statistik zurück.", "consoleStatsReset", self)
    addConsoleCommand("flowLinkIgnore", "Gebäude ausblenden (nach Index): flowLinkIgnore <nodeIdx>", "consoleIgnore", self)
    addConsoleCommand("flowLinkIgnoreName", "Alle Gebäude mit Namensteil ausblenden: flowLinkIgnoreName <Text>", "consoleIgnoreName", self)
    addConsoleCommand("flowLinkIgnored", "Listet ausgeblendete Gebäude.", "consoleIgnored", self)
    addConsoleCommand("flowLinkUnignore", "Ausblendung aufheben (Namensteil oder 'all'): flowLinkUnignore <Text|all>", "consoleUnignore", self)
    -- Debug-Diagnose an/aus zur Laufzeit.
    addConsoleCommand("flowLinkDebug", "Dev-Diagnose-Kommandos an/aus schalten.", "consoleToggleDebug", self)

    if FlowLinkMain.DEBUG then
        self:registerDebugConsoleCommands()
    end
    FlowLinkMain.consoleRegistered = true
end

-- Dev-only Diagnose-Kommandos (nur bei DEBUG registriert).
function FlowLinkMain:registerDebugConsoleCommands()
    if FlowLinkMain.debugConsoleRegistered then
        return
    end
    addConsoleCommand("flowLinkInspectStorage", "Debug: Ballenlager-Objekt ausgeben: flowLinkInspectStorage <nodeIdx>", "consoleInspectStorage", self)
    addConsoleCommand("flowLinkStorages", "Listet alle Ballen-/Palettenlager mit Index + Objektzahl.", "consoleStorages", self)
    addConsoleCommand("flowLinkInspectNode", "Debug: Spec-Flags/Produktion/Paletten eines Gebäudes: flowLinkInspectNode <nodeIdx>", "consoleInspectNode", self)
    addConsoleCommand("flowLinkTargets", "Debug: mögliche Ziele für ein Gut: flowLinkTargets <nodeIdx> <fillType>", "consoleTargets", self)
    addConsoleCommand("flowLinkScan", "Debug: alle Produktions-Placeables + warum eins fehlt.", "consoleScan", self)
    addConsoleCommand("flowLinkDump", "Debug ALLES: komplette spec_-Liste eines Gebäudes: flowLinkDump <Namensteil>", "consoleDump", self)
    addConsoleCommand("flowLinkFind", "Debug: wo steckt ein Gut? flowLinkFind <Text im Fill-Type>", "consoleFind", self)
    addConsoleCommand("flowLinkIcons", "Debug: Icon-Pfad + fileExists je Gebäude.", "consoleIcons", self)
    addConsoleCommand("flowLinkPallets", "Debug: alle Paletten der Welt + nächstes Gebäude + Radius.", "consolePallets", self)
    FlowLinkMain.debugConsoleRegistered = true
end

-- Schaltet die Dev-Diagnose zur Laufzeit um (registriert/aktiviert die Tools).
function FlowLinkMain:consoleToggleDebug()
    FlowLinkMain.DEBUG = not FlowLinkMain.DEBUG
    if FlowLinkMain.DEBUG then
        self:registerDebugConsoleCommands()
        return "FlowLink: Debug AN (Dev-Kommandos registriert; ggf. schon vorhandene bleiben)."
    end
    return "FlowLink: Debug AUS (Dev-Kommandos bleiben bis Neustart registriert, tun aber nichts Schädliches)."
end

-- Diagnose: warum zeigt ein Gebäude keine/falsche Outputs? Dumpt Spec-Flags,
-- UniqueId, Produktions-Fill-Type-Sets und (falls Stall) den Paletten-Spawner.
function FlowLinkMain:consoleInspectNode(nodeIdxStr)
    local nodeIdx = tonumber(nodeIdxStr)
    if nodeIdx == nil then
        return "Nutzung: flowLinkInspectNode <nodeIdx> (Index aus flowLinkNodes)"
    end
    local nodes = self.network:getSortedNodes(self:getPlayerFarmId())
    local node = nodes[nodeIdx]
    if node == nil then
        return "Ungültiger Index (siehe flowLinkNodes)."
    end
    local p = node.placeable
    print(string.format("FLOWLINK_NODE: [%d] %s  uniqueId=%s", nodeIdx, node:getName(), tostring(node:getUniqueId())))
    print(string.format("FLOWLINK_NODE: flags production=%s silo=%s husbandry=%s husbandryFood=%s objectStorage=%s manureHeap=%s",
        tostring(node.hasProduction), tostring(node.hasSilo), tostring(node.hasHusbandry),
        tostring(node.hasHusbandryFood), tostring(node.hasObjectStorage), tostring(node.hasManureHeap)))

    if node.hasProduction then
        local pp = node:getProductionPoint()
        local nProd = (pp and pp.productions) and #pp.productions or 0
        local function keys(t)
            local s = {}
            if type(t) == "table" then
                for k in pairs(t) do
                    table.insert(s, g_fillTypeManager:getFillTypeNameByIndex(k) or tostring(k))
                end
            end
            return #s > 0 and table.concat(s, ",") or "-"
        end
        print(string.format("FLOWLINK_NODE: production #productions=%d inputFillTypeIds=[%s] outputFillTypeIds=[%s]",
            nProd, keys(pp and pp.inputFillTypeIds), keys(pp and pp.outputFillTypeIds)))
        if pp and pp.productions then
            for i, prod in ipairs(pp.productions) do
                local ins, outs = {}, {}
                for _, e in ipairs(prod.inputs or {}) do table.insert(ins, tostring(e.type)) end
                for _, e in ipairs(prod.outputs or {}) do table.insert(outs, tostring(e.type)) end
                print(string.format("FLOWLINK_NODE:   prod[%d] id=%s in={%s} out={%s}",
                    i, tostring(prod.id), table.concat(ins, ","), table.concat(outs, ",")))
            end
        end
    end

    local hp = p.spec_husbandryPallets
    if hp ~= nil then
        local parts = {}
        for _, ft in ipairs(hp.fillTypes or {}) do
            table.insert(parts, string.format("%s: fill=%.0f pending=%.0f",
                g_fillTypeManager:getFillTypeNameByIndex(ft) or tostring(ft),
                (hp.fillLevels and hp.fillLevels[ft]) or 0,
                (hp.pendingLiters and hp.pendingLiters[ft]) or 0))
        end
        print("FLOWLINK_NODE: husbandryPallets -> " .. (#parts > 0 and table.concat(parts, " | ") or "keine fillTypes"))
    end

    return "FLOWLINK_NODE: Details siehe log.txt"
end

function FlowLinkMain:consoleStorages()
    local nodes = self.network:getSortedNodes(self:getPlayerFarmId())
    local lines = {}
    for i, node in ipairs(nodes) do
        if node.hasObjectStorage then
            local spec = node.placeable.spec_objectStorage
            local count = (spec and spec.numStoredObjects) or 0
            table.insert(lines, string.format("  [%d] %s  (%d Objekte)", i, node:getName(), count))
        end
    end
    if #lines == 0 then
        return "FlowLink: Keine Gebäude mit spec_objectStorage gefunden (deine Lager nutzen evtl. ein eigenes System)."
    end
    table.insert(lines, 1, string.format("FlowLink: %d Ballen-/Palettenlager (nimm eins mit >0 Objekten für flowLinkInspectStorage):", #lines))
    return table.concat(lines, "\n")
end

function FlowLinkMain:consoleInspectStorage(nodeIdxStr)
    local nodeIdx = tonumber(nodeIdxStr)
    if nodeIdx == nil then
        return "Nutzung: flowLinkInspectStorage <nodeIdx> (Index aus flowLinkNodes)"
    end
    local nodes = self.network:getSortedNodes(self:getPlayerFarmId())
    local node = nodes[nodeIdx]
    if node == nil then
        return "Ungültiger Index (siehe flowLinkNodes)."
    end
    if not node.hasObjectStorage then
        return "Gebäude ist kein Ballen-/Palettenlager."
    end
    local spec = node.placeable.spec_objectStorage
    local list = spec and spec.storedObjects
    if list == nil or #list == 0 then
        return "Lager leer — bitte einen Ballen/Palette einlagern und erneut versuchen."
    end
    print(string.format("FLOWLINK_INSPECT: numStored=%s, storedObjects=%d",
        tostring(spec.numStoredObjects), #list))

    -- Pro Objektklasse EIN Beispiel dumpen (bei gemischten Lagern Ballen+Palette),
    -- damit die Palette nicht verpasst wird. Klassenname über den Wrapper selbst.
    local classCount, classExample = {}, {}
    for _, obj in ipairs(list) do
        local cls = obj.REFERENCE_CLASS_NAME
            or (ClassUtil ~= nil and ClassUtil.getClassNameByObject ~= nil
                and ClassUtil.getClassNameByObject(obj))
            or "?"
        classCount[cls] = (classCount[cls] or 0) + 1
        classExample[cls] = classExample[cls] or obj
    end
    for cls, obj in pairs(classExample) do
        print(string.format("FLOWLINK_INSPECT: --- Klasse '%s' (%dx) ---", cls, classCount[cls]))
        if DebugUtil ~= nil and DebugUtil.printTableRecursively ~= nil then
            DebugUtil.printTableRecursively(obj, "  obj.", 0, 3)
        end
    end

    local levels = node:getObjectStorageLevels()
    local parts = {}
    for ft, l in pairs(levels) do
        table.insert(parts, string.format("%s=%.0f", g_fillTypeManager:getFillTypeNameByIndex(ft) or "?", l))
    end
    return "FLOWLINK_INSPECT: mein Leser -> "
        .. (#parts > 0 and table.concat(parts, ", ") or "NICHTS erkannt (Felder unbekannt; Struktur steht in der log.txt)")
end

function FlowLinkMain:getPlayerFarmId()
    local m = g_currentMission
    if m ~= nil and m.getFarmId ~= nil then
        local id = m:getFarmId()
        if id ~= nil and id ~= 0 then
            return id
        end
    end
    return nil
end

function FlowLinkMain:consoleNodes()
    local nodes = self.network:getSortedNodes(self:getPlayerFarmId())
    if #nodes == 0 then
        return "FlowLink: Keine eigenen Gebäude gefunden."
    end
    local lines = { string.format("FlowLink: %d eigene Gebäude:", #nodes) }
    for i, node in ipairs(nodes) do
        local outs = {}
        for _, o in ipairs(node:getOutputs()) do
            local ftName = g_fillTypeManager:getFillTypeNameByIndex(o.fillTypeIndex) or "?"
            local cfg = self.network:getOutputConfig(node:getUniqueId(), o.fillTypeIndex)
            local mode = cfg and cfg.mode or "hold"
            table.insert(outs, string.format("%s[%s](%d)", ftName, mode, math.floor(o.level)))
        end
        local ins = {}
        for _, i2 in ipairs(node:getInputs()) do
            table.insert(ins, g_fillTypeManager:getFillTypeNameByIndex(i2.fillTypeIndex) or "?")
        end
        table.insert(lines, string.format("  [%d] %s\n      OUT: %s\n      IN : %s",
            i, node:getName(),
            #outs > 0 and table.concat(outs, ", ") or "-",
            #ins > 0 and table.concat(ins, ", ") or "-"))
    end
    return table.concat(lines, "\n")
end

local function resolveNodeAndFillType(self, nodeIdxStr, fillTypeName)
    local nodeIdx = tonumber(nodeIdxStr)
    if nodeIdx == nil or fillTypeName == nil then
        return nil, nil, nil, "Ungültige Argumente."
    end
    local nodes = self.network:getSortedNodes(self:getPlayerFarmId())
    local node = nodes[nodeIdx]
    if node == nil then
        return nil, nil, nil, "Ungültiger Gebäude-Index (siehe flowLinkNodes)."
    end
    local ft = g_fillTypeManager:getFillTypeIndexByName(fillTypeName)
    if ft == nil then
        return nil, nil, nil, string.format("Unbekannter Fill-Type: %s", fillTypeName)
    end
    return node, ft, nodes, nil
end

-- Diagnose: ALLE Placeables kategorisieren, die Güter aufnehmen/abgeben könnten.
-- Zeigt pro Gebäude die erkannten Specs + ob FlowLink es als Node führt. So
-- sieht man, welche Spec ein "Wolle rein"-Gebäude nutzt (Factory? Verkauf?).
function FlowLinkMain:consoleScan()
    local mission = g_currentMission
    if mission == nil or mission.placeableSystem == nil then
        return "FlowLink: keine placeableSystem."
    end
    local playerFarm = self:getPlayerFarmId()

    -- Spec-Kandidaten: Name -> Test. "*" markiert von FlowLink unterstützte.
    local specs = {
        { "production*", function(p) return (p.spec_productionPoint ~= nil and p.spec_productionPoint.productionPoint ~= nil)
            or (p.spec_extendedProductionPoint ~= nil and p.spec_extendedProductionPoint.productionPoint ~= nil) end },
        { "factory*",    function(p) return p.spec_factory ~= nil and p.spec_factory.storage ~= nil end },
        { "silo*",       function(p) return p.spec_silo ~= nil end },
        { "husbandry*",  function(p) return p.spec_husbandry ~= nil end },
        { "husbPallets*",function(p) return p.spec_husbandryPallets ~= nil end },
        { "objectStore*",function(p) return p.spec_objectStorage ~= nil end },
        { "manureHeap*", function(p) return p.spec_manureHeap ~= nil end },
        { "SELLING(n/a)",function(p) return p.spec_sellingStation ~= nil end },
        { "BUYING(n/a)", function(p) return p.spec_buyingStation ~= nil end },
        { "greenhouse?", function(p) return p.spec_greenhouse ~= nil end },
        { "beehive?",    function(p) return p.spec_beehive ~= nil end },
    }

    local lines = { string.format("FlowLink SCAN (playerFarm=%s; '*'=unterstützt):", tostring(playerFarm)) }
    local nRelevant, nSupported = 0, 0
    for _, p in ipairs(mission.placeableSystem.placeables) do
        local found = {}
        for _, sp in ipairs(specs) do
            if sp[2](p) then table.insert(found, sp[1]) end
        end
        if #found > 0 then
            nRelevant = nRelevant + 1
            local name = (p.getName and p:getName()) or "?"
            local owner = (p.getOwnerFarmId and p:getOwnerFarmId()) or "?"
            local node = FlowNode.tryCreate(p)
            local mine = (owner == playerFarm)
            if node ~= nil and mine then nSupported = nSupported + 1 end
            local flag = node ~= nil and "NODE" or "----"
            if owner ~= playerFarm then flag = flag .. "/fremd(" .. tostring(owner) .. ")" end
            table.insert(lines, string.format("  %-22s %-18s [%s]", name:sub(1, 22),
                table.concat(found, ","), flag))
        end
    end
    table.insert(lines, string.format("-> %d güter-relevante Gebäude, davon %d als FlowLink-Node (deine Farm).",
        nRelevant, nSupported))
    print(table.concat(lines, "\n"))
    return string.format("FlowLink SCAN: %d relevante Gebäude (Details im log.txt).", nRelevant)
end

-- ALLES-IN-EINEM-DIAGNOSE. OHNE Argument: dumpt ALLE deine eigenen Gebäude mit
-- kompletter spec_-Liste + In/Outputs + Produktions-Hinweisen, plus am Ende eine
-- Übersicht aller vorkommenden Specs (markiert nicht-unterstützte). MIT Argument:
-- nur Gebäude, deren Name den Text enthält (auch fremde Farmen). So sehen wir
-- ohne Raten, welche Spezialisierung ein unbekanntes "Produktions"-Gebäude nutzt.
FlowLinkMain.SUPPORTED_SPECS = {
    productionPoint = true, extendedProductionPoint = true, factory = true,
    silo = true, husbandry = true, husbandryFood = true, husbandryPallets = true,
    husbandryMilk = true, husbandryLiquidManure = true, husbandryStraw = true,
    husbandryWater = true, objectStorage = true, manureHeap = true,
}

function FlowLinkMain:consoleDump(nameSub)
    local mission = g_currentMission
    if mission == nil or mission.placeableSystem == nil then
        return "FlowLink: keine placeableSystem."
    end
    local playerFarm = self:getPlayerFarmId()
    local needle = (nameSub ~= nil and nameSub ~= "") and nameSub:lower() or nil
    local hits = 0
    local specSeen = {}   -- specName -> Anzahl Gebäude (deine Farm)
    local out = { string.format("FlowLink DUMP (playerFarm=%s%s):",
        tostring(playerFarm), needle and (", Filter='" .. nameSub .. "'") or ", ALLE eigenen") }

    for _, p in ipairs(mission.placeableSystem.placeables) do
        local name = (p.getName and p:getName()) or ""
        local owner = (p.getOwnerFarmId and p:getOwnerFarmId()) or nil

        -- spec_-Schlüssel sammeln.
        local specs = {}
        for k in pairs(p) do
            if type(k) == "string" and k:sub(1, 5) == "spec_" then
                table.insert(specs, k:sub(6))
            end
        end
        table.sort(specs)

        -- Auswahl: mit Filter -> Namensteil (jede Farm); ohne -> nur eigene Farm
        -- und nur Gebäude, die überhaupt irgendeine spec_ haben.
        local include
        if needle ~= nil then
            include = name ~= "" and name:lower():find(needle, 1, true) ~= nil
        else
            include = (owner == playerFarm) and #specs > 0
        end

        if include then
            hits = hits + 1
            local node = FlowNode.tryCreate(p)

            -- unbekannte (nicht unterstützte) Specs markieren.
            local marked = {}
            for _, sName in ipairs(specs) do
                if needle == nil and owner == playerFarm then
                    specSeen[sName] = (specSeen[sName] or 0) + 1
                end
                table.insert(marked, FlowLinkMain.SUPPORTED_SPECS[sName] and sName or (sName .. "(?)"))
            end

            table.insert(out, string.format("--- %s  (owner=%s, %s) ---",
                name ~= "" and name or "?", tostring(owner), node ~= nil and "NODE" or "nicht erkannt"))
            table.insert(out, "  specs: " .. table.concat(marked, ", "))

            if node ~= nil then
                local o = {}
                for _, e in ipairs(node:getOutputs()) do
                    table.insert(o, string.format("%s=%d",
                        g_fillTypeManager:getFillTypeNameByIndex(e.fillTypeIndex) or "?", math.floor(e.level or 0)))
                end
                local ins = {}
                for _, e in ipairs(node:getInputs()) do
                    table.insert(ins, string.format("%s(frei %d)",
                        g_fillTypeManager:getFillTypeNameByIndex(e.fillTypeIndex) or "?", math.floor(e.freeCapacity or 0)))
                end
                table.insert(out, "  OUT: " .. (#o > 0 and table.concat(o, ", ") or "-"))
                table.insert(out, "  IN : " .. (#ins > 0 and table.concat(ins, ", ") or "-"))
            end

            local pp = p.spec_productionPoint and p.spec_productionPoint.productionPoint
            if pp ~= nil then
                table.insert(out, string.format("  productionPoint: JA (productions=%d)",
                    pp.productions and #pp.productions or 0))
            elseif p.spec_productionPoint ~= nil then
                table.insert(out, "  spec_productionPoint da, aber .productionPoint == nil")
            end
        end
    end

    -- Übersicht: welche Specs kommen bei dir vor, welche kann FlowLink (noch) nicht?
    if needle == nil then
        local supported, unknown = {}, {}
        for sName, cnt in pairs(specSeen) do
            local entry = string.format("%s x%d", sName, cnt)
            if FlowLinkMain.SUPPORTED_SPECS[sName] then
                table.insert(supported, entry)
            else
                table.insert(unknown, entry)
            end
        end
        table.sort(supported); table.sort(unknown)
        table.insert(out, "==== SPEC-ÜBERSICHT (deine Farm) ====")
        table.insert(out, "  unterstützt: " .. (table.concat(supported, ", ")))
        table.insert(out, "  NICHT unterstützt (Kandidaten für Anbindung): "
            .. (#unknown > 0 and table.concat(unknown, ", ") or "-- keine --"))
    end

    if hits == 0 then
        return "FlowLink DUMP: nichts gefunden."
    end
    print(table.concat(out, "\n"))
    return string.format("FlowLink DUMP: %d Gebäude ausgegeben (Details im log.txt).", hits)
end

-- Blendet das Gebäude mit dem angegebenen Index (aus flowLinkNodes) aus.
function FlowLinkMain:consoleIgnore(nodeIdxStr)
    local nodeIdx = tonumber(nodeIdxStr)
    if nodeIdx == nil then
        return "Nutzung: flowLinkIgnore <nodeIdx> (Index aus flowLinkNodes)"
    end
    local node = self.network:getSortedNodes(self:getPlayerFarmId())[nodeIdx]
    if node == nil then
        return "Ungültiger Index (siehe flowLinkNodes)."
    end
    self.network:setIgnored(node:getUniqueId(), node:getName(), true)
    return string.format("FlowLink: '%s' ausgeblendet.", node:getName())
end

-- Blendet ALLE eigenen Gebäude aus, deren Name den Text enthält (z.B. "Dorfbewohner").
function FlowLinkMain:consoleIgnoreName(sub)
    if sub == nil or sub == "" then
        return "Nutzung: flowLinkIgnoreName <Text>  (z.B. flowLinkIgnoreName Dorfbewohner)"
    end
    local needle = sub:lower()
    local n = 0
    for _, node in ipairs(self.network:getSortedNodes(self:getPlayerFarmId())) do
        local name = node:getName() or ""
        if name:lower():find(needle, 1, true) then
            self.network:setIgnored(node:getUniqueId(), name, true)
            n = n + 1
        end
    end
    return string.format("FlowLink: %d Gebäude mit '%s' ausgeblendet.", n, sub)
end

function FlowLinkMain:consoleIgnored()
    local lines = {}
    for _, name in pairs(self.network.ignoredNodes) do
        table.insert(lines, "  " .. tostring(name))
    end
    if #lines == 0 then
        return "FlowLink: keine ausgeblendeten Gebäude."
    end
    table.sort(lines)
    table.insert(lines, 1, string.format("FlowLink: %d ausgeblendete Gebäude:", #lines))
    return table.concat(lines, "\n")
end

-- Hebt Ausblendung auf: nach Namensteil des gespeicherten Namens, oder 'all'.
function FlowLinkMain:consoleUnignore(sub)
    if sub == nil or sub == "" then
        return "Nutzung: flowLinkUnignore <Text|all>"
    end
    local n = 0
    if sub:lower() == "all" then
        for id in pairs(self.network.ignoredNodes) do
            self.network.ignoredNodes[id] = nil
            n = n + 1
        end
    else
        local needle = sub:lower()
        for id, name in pairs(self.network.ignoredNodes) do
            if tostring(name):lower():find(needle, 1, true) then
                self.network.ignoredNodes[id] = nil
                n = n + 1
            end
        end
    end
    return string.format("FlowLink: Ausblendung für %d Gebäude aufgehoben.", n)
end

-- Diagnose: Icon-Pfad + fileExists je Gebäude. Zeigt, wo fileExists ein
-- gültiges Icon fälschlich als fehlend meldet (False-Negative bei Archiven).
function FlowLinkMain:consoleIcons()
    local nodes = self.network:getSortedNodes(self:getPlayerFarmId(), true)
    local lines = { "FlowLink ICONS (exists | Pfad):" }
    for _, node in ipairs(nodes) do
        local p = node.placeable
        local file = p.storeItem and p.storeItem.imageFilename
        if file ~= nil then
            local ok = (fileExists ~= nil) and fileExists(file)
            table.insert(lines, string.format("  [%s] %-26s %s",
                ok and "JA " or "NEIN", (node:getName() or "?"):sub(1, 26), file))
        else
            table.insert(lines, string.format("  [--] %-26s (kein imageFilename)", (node:getName() or "?"):sub(1, 26)))
        end
    end
    print(table.concat(lines, "\n"))
    return string.format("FlowLink ICONS: %d Gebäude (Details im log.txt).", #nodes)
end

-- Diagnose OHNE Argument: listet ALLE Paletten-Fahrzeuge der Welt mit Fill-Type,
-- Menge, Besitzer + nächstem eigenen Gebäude + Distanz + ob im Pickup-Radius.
-- So sieht man sofort, ob z.B. Wollpaletten frei rumstehen (und warum sie nicht
-- erfasst werden), ohne vorher einen Index raussuchen zu müssen.
function FlowLinkMain:consolePallets()
    local vs = g_currentMission and g_currentMission.vehicleSystem
    local list = vs and vs.vehicles or {}
    local nodes = self.network:getSortedNodes(self:getPlayerFarmId(), true)
    local radius = FlowNode.PALLET_PICKUP_RADIUS
    local out = { string.format("FlowLink PALLETS (Pickup-Radius=%dm):", radius) }
    local n = 0

    for _, v in ipairs(list) do
        local ps = v ~= nil and v.spec_pallet
        local fu = ps and ps.fillUnitIndex
        if fu ~= nil and v.rootNode ~= nil and entityExists(v.rootNode) then
            n = n + 1
            local x, _, z = getWorldTranslation(v.rootNode)
            local ftIdx = v.getFillUnitFillType and v:getFillUnitFillType(fu)
            local lvl = v.getFillUnitFillLevel and v:getFillUnitFillLevel(fu) or 0
            local owner = v.getOwnerFarmId and v:getOwnerFarmId()

            -- nächstes eigenes Gebäude bestimmen
            local bestName, bestDist = "-", math.huge
            for _, node in ipairs(nodes) do
                local nx, nz = node:getPosition()
                local d = math.sqrt((x - nx) ^ 2 + (z - nz) ^ 2)
                if d < bestDist then bestDist = d; bestName = node:getName() end
            end

            table.insert(out, string.format("  %-18s lvl=%-5.0f owner=%s  -> %s (%.0fm)%s",
                g_fillTypeManager:getFillTypeNameByIndex(ftIdx) or "?", lvl, tostring(owner),
                bestName, bestDist, bestDist <= radius and "  IM RADIUS" or "  (zu weit)"))
        end
    end

    if n == 0 then
        table.insert(out, "  (keine Paletten-Fahrzeuge in der Welt)")
    end

    -- objectStorage aller eigenen Gebäude mit Inhalt (kein Index noetig).
    table.insert(out, "-- objectStorage (Gebäude mit gelagerten Objekten) --")
    local anyStore = false
    for _, node in ipairs(nodes) do
        local spec = node.placeable.spec_objectStorage
        local cnt = spec and spec.numStoredObjects or 0
        if spec ~= nil and cnt ~= nil and cnt > 0 then
            anyStore = true
            local levels = node:getObjectStorageLevels()
            local parts = {}
            for ft, l in pairs(levels) do
                table.insert(parts, string.format("%s=%.0f", g_fillTypeManager:getFillTypeNameByIndex(ft) or "?", l))
            end
            local recog = #parts > 0 and table.concat(parts, ", ") or "NICHTS ERKANNT"
            table.insert(out, string.format("  %s: numStored=%d, erkannt: %s", node:getName(), cnt, recog))
            -- Bei unerkanntem Inhalt die Struktur des 1. Objekts dumpen (zum Fix).
            if #parts == 0 and spec.storedObjects and spec.storedObjects[1] and DebugUtil then
                print(string.format("FLOWLINK_STORE_DUMP: %s -> Struktur des 1. Objekts:", node:getName()))
                DebugUtil.printTableRecursively(spec.storedObjects[1], "  obj.", 0, 3)
            end
        end
    end
    if not anyStore then
        table.insert(out, "  (keine Gebäude mit gelagerten Objekten)")
    end

    print(table.concat(out, "\n"))
    return string.format("FlowLink PALLETS: %d Paletten + objectStorage (Details im log.txt).", n)
end

-- Trace: WO steckt ein Gut gerade? Findet alle Fill-Types, deren Name den Text
-- enthält, und zeigt pro Gut: welche Gebäude es HABEN (Level>0) und welche es
-- ANNEHMEN (freie Kapazität). Ideal um Ketten wie Wolle (SHEEPWOOL_*) zu folgen.
function FlowLinkMain:consoleFind(sub)
    if sub == nil or sub == "" then
        return "Nutzung: flowLinkFind <Text im Fill-Type>  (z.B. flowLinkFind wool)"
    end
    local needle = sub:lower()
    local nodes = self.network:getSortedNodes(self:getPlayerFarmId())

    -- passende Fill-Types über die vorhandenen Node-Outputs/-Inputs sammeln.
    local fts = {}
    local function consider(ft)
        local nm = g_fillTypeManager:getFillTypeNameByIndex(ft)
        if nm ~= nil and nm:lower():find(needle, 1, true) then fts[ft] = nm end
    end
    for _, node in ipairs(nodes) do
        for _, e in ipairs(node:getOutputs()) do consider(e.fillTypeIndex) end
        for _, e in ipairs(node:getInputs()) do consider(e.fillTypeIndex) end
    end

    local out = { string.format("FlowLink FIND '%s':", sub) }
    local any = false
    for ft, nm in pairs(fts) do
        any = true
        local has, takes = {}, {}
        for _, node in ipairs(nodes) do
            local lvl = node:getOutputLevel(ft)
            if lvl and lvl > 0.5 then
                table.insert(has, string.format("%s=%d", node:getName(), math.floor(lvl)))
            end
            if node:supportsInput(ft) then
                local free = node:getInputFreeCapacity(ft)
                if free and free > 0.5 then
                    table.insert(takes, string.format("%s(frei %d)", node:getName(), math.floor(free)))
                end
            end
        end
        table.insert(out, string.format("  [%s]", nm))
        table.insert(out, "     HAT:   " .. (#has > 0 and table.concat(has, ", ") or "-- nirgends --"))
        table.insert(out, "     NIMMT: " .. (#takes > 0 and table.concat(takes, ", ") or "-- niemand --"))
    end
    if not any then
        return string.format("FlowLink FIND: kein Fill-Type mit '%s' bei deinen Gebäuden.", sub)
    end
    print(table.concat(out, "\n"))
    return "FlowLink FIND: Details im log.txt."
end

-- Diagnose: welche Ziele findet FlowLink für <nodeIdx> + <fillType>?
-- Beantwortet "kann Wolle in Produktion X / Mist in die BGA fließen?".
function FlowLinkMain:consoleTargets(nodeIdxStr, fillTypeName)
    local node, ft, nodeList, err = resolveNodeAndFillType(self, nodeIdxStr, fillTypeName)
    if node == nil then
        return "FlowLink: " .. err
    end
    local ftTitle = g_fillTypeManager:getFillTypeTitleByIndex(ft) or "?"
    local nodeMap = self.network:buildNodeMap()
    local farmId = node:getFarmId()
    local sourceId = node:getUniqueId()

    -- Alle eigenen Gebäude prüfen, die diesen Fill-Type als Input annehmen.
    local rows = {}
    for _, other in pairs(nodeMap) do
        if other:getUniqueId() ~= sourceId and other:getFarmId() == farmId
            and other:supportsInput(ft) then
            local free = other:getInputFreeCapacity(ft)
            table.insert(rows, { name = other:getName(), free = free })
        end
    end
    table.sort(rows, function(a, b) return a.free > b.free end)

    if #rows == 0 then
        return string.format("FlowLink: KEIN eigenes Gebäude nimmt '%s' als Input an. "
            .. "-> Verteilen findet kein Ziel (Gut wird evtl. nur per Hand/Trigger angenommen).", ftTitle)
    end
    local lines = { string.format("FlowLink: Mögliche Ziele für '%s' (freie Kapazität):", ftTitle) }
    for _, r in ipairs(rows) do
        table.insert(lines, string.format("  %s  (frei: %d L)%s",
            r.name, math.floor(r.free), r.free <= 0.0001 and "  <- VOLL, wird übersprungen" or ""))
    end
    return table.concat(lines, "\n")
end

function FlowLinkMain:consoleMode(nodeIdxStr, fillTypeName, mode)
    local node, ft, _, err = resolveNodeAndFillType(self, nodeIdxStr, fillTypeName)
    if node == nil then
        return "FlowLink: " .. err
    end
    mode = mode and mode:lower() or ""
    local valid = { hold = true, distribute = true, sell = true, store = true, discard = true }
    if not valid[mode] then
        return "Modus muss sein: hold | distribute | sell | store | discard"
    end
    if not node:supportsOutput(ft) then
        return "FlowLink: Dieses Gebäude liefert diesen Fill-Type nicht."
    end
    self.network:setMode(node:getUniqueId(), ft, mode)
    return string.format("FlowLink: %s / %s -> Modus '%s'.",
        node:getName(), g_fillTypeManager:getFillTypeTitleByIndex(ft) or "?", mode)
end

-- Ein ODER mehrere Ziele pinnen: flowLinkPin <idx> <fillType> <zielIdx> [zielIdx2] ...
function FlowLinkMain:consolePin(nodeIdxStr, fillTypeName, ...)
    local node, ft, nodes, err = resolveNodeAndFillType(self, nodeIdxStr, fillTypeName)
    if node == nil then
        return "FlowLink: " .. err
    end
    local cfg = self.network:getOrCreateOutputConfig(node:getUniqueId(), ft)
    cfg:clearTargets()
    cfg.mode = FlowOutput.MODE_DISTRIBUTE
    local names = {}
    for _, s in ipairs({ ... }) do
        local target = nodes[tonumber(s or "")]
        if target ~= nil and target:supportsInput(ft) then
            cfg:toggleTarget(target:getUniqueId())
            table.insert(names, target:getName())
        end
    end
    if #names == 0 then
        return "FlowLink: keine gültigen Ziele. Nutzung: flowLinkPin <idx> <fillType> <zielIdx> [zielIdx2] ..."
    end
    return string.format("FlowLink: %s / %s -> gepinnt auf %s [%s].",
        node:getName(), g_fillTypeManager:getFillTypeTitleByIndex(ft) or "?",
        table.concat(names, ", "), cfg.splitMode)
end

-- Aufteilungsmodus setzen: flowLinkSplit <idx> <fillType> <priority|even>
function FlowLinkMain:consoleSplit(nodeIdxStr, fillTypeName, modeStr)
    local node, ft, _, err = resolveNodeAndFillType(self, nodeIdxStr, fillTypeName)
    if node == nil then
        return "FlowLink: " .. err
    end
    modeStr = modeStr and modeStr:lower() or ""
    if modeStr ~= FlowOutput.SPLIT_PRIORITY and modeStr ~= FlowOutput.SPLIT_EVEN then
        return "FlowLink: Split muss 'priority' oder 'even' sein."
    end
    local cfg = self.network:getOrCreateOutputConfig(node:getUniqueId(), ft)
    cfg.splitMode = modeStr
    return string.format("FlowLink: %s / %s -> Aufteilung '%s'.",
        node:getName(), g_fillTypeManager:getFillTypeTitleByIndex(ft) or "?", modeStr)
end

function FlowLinkMain:consoleList()
    local outputs = self.network.outputs
    local nodeMap = self.network:buildNodeMap()
    local lines = {}
    for _, o in pairs(outputs) do
        if o.mode ~= FlowOutput.MODE_HOLD or o:hasTargets() then
            local node = nodeMap[o.nodeUniqueId]
            local targetStr = ""
            if o:hasTargets() then
                local names = {}
                for _, id in ipairs(o.targetUniqueIds) do
                    local t = nodeMap[id]
                    table.insert(names, t and t:getName() or "?")
                end
                targetStr = string.format(" -> %s [%s]", table.concat(names, ", "), o.splitMode)
            end
            table.insert(lines, string.format("  %s / %s | %s%s | zuletzt %.0f L",
                node and node:getName() or "?(fehlt)",
                g_fillTypeManager:getFillTypeTitleByIndex(o.fillTypeIndex) or "?",
                o.mode, targetStr, o.lastMovedLiters or 0))
        end
    end
    if #lines == 0 then
        return "FlowLink: Keine konfigurierten Outputs."
    end
    table.insert(lines, 1, string.format("FlowLink: %d konfigurierte Output(s):", #lines))
    return table.concat(lines, "\n")
end

function FlowLinkMain:consoleTick()
    self.network.debugTick = FlowLinkMain.DEBUG
    self.network:tick()
    self.network.debugTick = false
    return "FlowLink: Verteil-Tick ausgeführt."
        .. (FlowLinkMain.DEBUG and " Details siehe FLOWLINK_TICK-Zeilen im Log." or "")
end

-- Zeigt die gesammelte Statistik: Summen, Netto, Top-Güter + 24h-Durchsatz.
function FlowLinkMain:consoleStats()
    local stats = self.network ~= nil and self.network.stats
    if stats == nil then
        return "FlowLink: keine Statistik verfügbar."
    end
    local function liters(v) return string.format("%.0f L", v or 0) end
    local function money(v) return string.format("%.0f", v or 0) end

    local t = stats:getTotals()
    local avg, peak = stats:getHourlyStats()
    local lines = {
        "FlowLink STATISTIK (Lebenszeit):",
        string.format("  bewegt=%s  verkauft=%s  verworfen=%s", liters(t.moved), liters(t.sold), liters(t.discarded)),
        string.format("  Erlöse=%s  Gebühren=%s  Wasser=%s  -> NETTO=%s",
            money(t.revenue), money(t.fees), money(t.waterCost), money(t.net)),
        string.format("  24h-Durchsatz: Ø %s/h, Spitze %s/h", liters(avg), liters(peak)),
        "  Top-Güter (bewegt+verkauft+verworfen):",
    }
    local rows = stats:getFillTypeRows()
    for i = 1, math.min(8, #rows) do
        local r = rows[i]
        table.insert(lines, string.format("    %2d. %-22s %s (bewegt %s, verk %s, verw %s)",
            i, (g_fillTypeManager:getFillTypeTitleByIndex(r.fillTypeIndex) or "?"):sub(1, 22),
            liters(r.total), liters(r.moved), liters(r.sold), liters(r.discarded)))
    end
    if #rows == 0 then
        table.insert(lines, "    (noch keine Bewegung erfasst -- warte einen Tick / flowLinkTick)")
    end

    local nodeMap = self.network:buildNodeMap(true)
    local top = stats:getTopNodes(5)
    if #top > 0 then
        table.insert(lines, "  Aktivste Gebäude (Laufzeit):")
        for i, n in ipairs(top) do
            local node = nodeMap[n.uniqueId]
            table.insert(lines, string.format("    %2d. %-24s %s", i,
                (node and node:getName() or "?"):sub(1, 24), liters(n.total)))
        end
    end
    print(table.concat(lines, "\n"))
    return "FlowLink STATISTIK: Details im log.txt."
end

function FlowLinkMain:consoleStatsReset()
    if self.network ~= nil and self.network.stats ~= nil then
        self.network.stats:reset()
        return "FlowLink: Statistik zurückgesetzt."
    end
    return "FlowLink: keine Statistik verfügbar."
end

addModEventListener(FlowLinkMain)
