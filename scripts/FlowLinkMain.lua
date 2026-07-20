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

function FlowLinkMain:registerConsoleCommands()
    if FlowLinkMain.consoleRegistered then
        return
    end
    addConsoleCommand("flowLinkNodes", "Listet eigene Gebäude mit Outputs/Inputs.", "consoleNodes", self)
    addConsoleCommand("flowLinkMode", "Modus setzen: flowLinkMode <nodeIdx> <fillType> <hold|distribute|sell|store>", "consoleMode", self)
    addConsoleCommand("flowLinkPin", "Ziel pinnen: flowLinkPin <nodeIdx> <fillType> <zielIdx>", "consolePin", self)
    addConsoleCommand("flowLinkList", "Listet alle konfigurierten Outputs.", "consoleList", self)
    addConsoleCommand("flowLinkTick", "Löst sofort einen Verteil-Tick aus.", "consoleTick", self)
    addConsoleCommand("flowLinkInspectStorage", "Debug: Ballenlager-Objekt ausgeben: flowLinkInspectStorage <nodeIdx>", "consoleInspectStorage", self)
    addConsoleCommand("flowLinkStorages", "Listet alle Ballen-/Palettenlager mit Index + Objektzahl.", "consoleStorages", self)
    FlowLinkMain.consoleRegistered = true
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
    local obj = spec and spec.storedObjects and spec.storedObjects[1]
    if obj == nil then
        return "Lager leer — bitte einen Ballen/Palette einlagern und erneut versuchen."
    end
    print("FLOWLINK_INSPECT: numStored=" .. tostring(spec.numStoredObjects))
    if DebugUtil ~= nil and DebugUtil.printTableRecursively ~= nil then
        DebugUtil.printTableRecursively(obj, "  obj.", 0, 2)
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

function FlowLinkMain:consoleMode(nodeIdxStr, fillTypeName, mode)
    local node, ft, _, err = resolveNodeAndFillType(self, nodeIdxStr, fillTypeName)
    if node == nil then
        return "FlowLink: " .. err
    end
    mode = mode and mode:lower() or ""
    local valid = { hold = true, distribute = true, sell = true, store = true }
    if not valid[mode] then
        return "Modus muss sein: hold | distribute | sell | store"
    end
    if not node:supportsOutput(ft) then
        return "FlowLink: Dieses Gebäude liefert diesen Fill-Type nicht."
    end
    self.network:setMode(node:getUniqueId(), ft, mode)
    return string.format("FlowLink: %s / %s -> Modus '%s'.",
        node:getName(), g_fillTypeManager:getFillTypeTitleByIndex(ft) or "?", mode)
end

function FlowLinkMain:consolePin(nodeIdxStr, fillTypeName, targetIdxStr)
    local node, ft, nodes, err = resolveNodeAndFillType(self, nodeIdxStr, fillTypeName)
    if node == nil then
        return "FlowLink: " .. err
    end
    local targetIdx = tonumber(targetIdxStr)
    local target = targetIdx and nodes[targetIdx]
    if target == nil then
        return "FlowLink: Ungültiger Ziel-Index."
    end
    if not target:supportsInput(ft) then
        return "FlowLink: Ziel nimmt diesen Fill-Type nicht auf."
    end
    self.network:setTarget(node:getUniqueId(), ft, target:getUniqueId())
    return string.format("FlowLink: %s / %s -> gepinnt auf %s (Modus verteilen).",
        node:getName(), g_fillTypeManager:getFillTypeTitleByIndex(ft) or "?", target:getName())
end

function FlowLinkMain:consoleList()
    local outputs = self.network.outputs
    local nodeMap = self.network:buildNodeMap()
    local lines = {}
    for _, o in pairs(outputs) do
        if o.mode ~= FlowOutput.MODE_HOLD or o.targetUniqueId ~= nil then
            local node = nodeMap[o.nodeUniqueId]
            local target = o.targetUniqueId and nodeMap[o.targetUniqueId]
            table.insert(lines, string.format("  %s / %s | %s%s | zuletzt %.0f L",
                node and node:getName() or "?(fehlt)",
                g_fillTypeManager:getFillTypeTitleByIndex(o.fillTypeIndex) or "?",
                o.mode,
                target and (" -> " .. target:getName()) or "",
                o.lastMovedLiters or 0))
        end
    end
    if #lines == 0 then
        return "FlowLink: Keine konfigurierten Outputs."
    end
    table.insert(lines, 1, string.format("FlowLink: %d konfigurierte Output(s):", #lines))
    return table.concat(lines, "\n")
end

function FlowLinkMain:consoleTick()
    self.network.debugTick = true
    self.network:tick()
    self.network.debugTick = false
    return "FlowLink: Verteil-Tick ausgeführt (Details siehe FLOWLINK_TICK-Zeilen im Log / flowLinkList)."
end

addModEventListener(FlowLinkMain)
