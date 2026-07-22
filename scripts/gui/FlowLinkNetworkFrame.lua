--
-- FlowLinkNetworkFrame
--
-- Die Master-Detail-Seite des eigenen FlowLink-Menüs (TabbedMenuFrameElement,
-- Muster nach Courseplay CpCourseManagerFrame):
--   Typ-Filter (Produktionen/Silos/Ställe)
--   links  = eigene Gebäude des Typs
--   rechts = Outputs des gewählten Gebäudes (Modus + Ziel + Füllstand)
--

FlowLinkNetworkFrame = {}
local FlowLinkNetworkFrame_mt = Class(FlowLinkNetworkFrame, TabbedMenuFrameElement)

FlowLinkNetworkFrame.TYPE_PRODUCTION = 1
FlowLinkNetworkFrame.TYPE_SILO = 2
FlowLinkNetworkFrame.TYPE_HUSBANDRY = 3

function FlowLinkNetworkFrame.new(target, mt)
    local self = TabbedMenuFrameElement.new(target, mt or FlowLinkNetworkFrame_mt)
    self.buildingItems = {}
    self.outputItems = {}
    self.targetItems = {}
    self.typeIndex = FlowLinkNetworkFrame.TYPE_PRODUCTION
    self.selectedBuildingIndex = 1
    self.selectedOutputIndex = 1
    self.showHiddenView = false   -- false = aktive Gebäude, true = ausgeblendete
    return self
end

-- Je Gebäudetyp eine eigene XML-Datei (eindeutiger Root-Name) -> 3 echte Pages.
FlowLinkNetworkFrame.PAGE_DEFS = {
    { file = "FlowLinkPageProduction.xml", name = "flowLinkPageProduction", type = 1 },
    { file = "FlowLinkPageSilo.xml", name = "flowLinkPageSilo", type = 2 },
    { file = "FlowLinkPageHusbandry.xml", name = "flowLinkPageHusbandry", type = 3 },
}

function FlowLinkNetworkFrame.setupGui(modDirectory)
    for _, def in ipairs(FlowLinkNetworkFrame.PAGE_DEFS) do
        local frame = FlowLinkNetworkFrame.new()
        frame.fixedType = def.type
        g_gui:loadGui(Utils.getFilename("scripts/gui/" .. def.file, modDirectory),
            def.name, frame, true)
    end
end

function FlowLinkNetworkFrame:initialize(menu)
    self.menu = menu
end

function FlowLinkNetworkFrame:onGuiSetupFinished()
    FlowLinkNetworkFrame:superClass().onGuiSetupFinished(self)

    if self.buildingList ~= nil then
        self.buildingList:setDataSource(self)
        self.buildingList:setDelegate(self)
    end
    if self.outputList ~= nil then
        self.outputList:setDataSource(self)
        self.outputList:setDelegate(self)
    end
    if self.targetList ~= nil then
        self.targetList:setDataSource(self)
        self.targetList:setDelegate(self)
    end
    if self.typePaging ~= nil then
        if self.typePaging.setTexts ~= nil then
            self.typePaging:setTexts({
                g_i18n:getText("flowlink_type_production"),
                g_i18n:getText("flowlink_type_silo"),
                g_i18n:getText("flowlink_type_husbandry"),
            })
        else
            self.typePaging:addText(g_i18n:getText("flowlink_type_production"))
            self.typePaging:addText(g_i18n:getText("flowlink_type_silo"))
            self.typePaging:addText(g_i18n:getText("flowlink_type_husbandry"))
        end
        if self.typePaging.setState ~= nil then
            self.typePaging:setState(self.typeIndex, true)
        end
    end
    if self.leftColumnHeader ~= nil then
        self.leftColumnHeader:setText(g_i18n:getText("flowlink_col_building"))
    end
    if self.rightColumnHeader ~= nil then
        self.rightColumnHeader:setText(g_i18n:getText("flowlink_col_output"))
    end
    self:setupDetailPanel()
end

-- Detail-Panel: < >-Umschalter fürs gewählte Gut (nur wo im XML vorhanden).
local function setDetailLabel(option, text)
    if option ~= nil then
        local lbl = option:getDescendantByName("label")
        if lbl ~= nil then lbl:setText(text) end
    end
end

local function tintDetailRow(row)
    if row == nil or row.setImageColor == nil then return end
    if g_gui ~= nil and g_gui.presets ~= nil and g_gui.presets["fs25_colorGreyDark"] ~= nil then
        row:setImageColor(1, unpack(GuiUtils.getColorArray(g_gui.presets["fs25_colorGreyDark"])))
    else
        row:setImageColor(1, 0.1, 0.11, 0.14, 0.6)
    end
end

function FlowLinkNetworkFrame:setupDetailPanel()
    tintDetailRow(self.modeRow)
    tintDetailRow(self.rateRow)
    tintDetailRow(self.splitRow)
    if self.modeOption ~= nil then
        local texts = {}
        for _, m in ipairs(FlowOutput.MODES) do
            table.insert(texts, g_i18n:getText(FlowOutput.MODE_L10N[m]))
        end
        self.modeOption:setTexts(texts)
        setDetailLabel(self.modeOption, g_i18n:getText("flowlink_label_mode"))
    end
    if self.rateOption ~= nil then
        local texts = {}
        for _, v in ipairs(FlowOutput.RATE_PRESETS) do
            table.insert(texts, v == false and g_i18n:getText("flowlink_rateUnlimited") or string.format("%d L/h", v))
        end
        self.rateOption:setTexts(texts)
        setDetailLabel(self.rateOption, g_i18n:getText("flowlink_label_rate"))
    end
    if self.splitOption ~= nil then
        self.splitOption:setTexts({
            g_i18n:getText("flowlink_split_priority"),
            g_i18n:getText("flowlink_split_even"),
        })
        setDetailLabel(self.splitOption, g_i18n:getText("flowlink_label_split"))
    end
end

-- Konfig des aktuell gewählten Ausgangs (angelegt, falls noch nicht vorhanden).
function FlowLinkNetworkFrame:getSelectedCfg()
    local building = self:getSelectedBuilding()
    local item = self:getSelectedOutput()
    local network = self:getNetwork()
    if building == nil or item == nil or network == nil then
        return nil
    end
    return network:getOrCreateOutputConfig(building:getUniqueId(), item.fillTypeIndex)
end

-- Widget-Stände auf den gewählten Ausgang setzen (ohne onClick auszulösen).
function FlowLinkNetworkFrame:refreshDetailPanel()
    local cfg = self:getSelectedCfg()
    if self.modeOption ~= nil and cfg ~= nil then
        local idx = 1
        for i, m in ipairs(FlowOutput.MODES) do if m == cfg.mode then idx = i break end end
        self.modeOption:setState(idx, false)
    end
    if self.rateOption ~= nil and cfg ~= nil then
        local idx = 1
        for i, v in ipairs(FlowOutput.RATE_PRESETS) do
            local val = (v == false) and nil or v
            if val == cfg.ratePerHour then idx = i break end
        end
        self.rateOption:setState(idx, false)
    end
    if self.splitOption ~= nil and cfg ~= nil then
        self.splitOption:setState(cfg.splitMode == FlowOutput.SPLIT_EVEN and 2 or 1, false)
    end
    -- Aufteilungs-ZEILE nur bei >1 Ziel zeigen (sonst leerer grauer Kasten).
    if self.splitRow ~= nil and self.splitRow.setVisible ~= nil then
        self.splitRow:setVisible(cfg ~= nil and #cfg.targetUniqueIds > 1)
    end
end

function FlowLinkNetworkFrame:onModeOption()
    local cfg = self:getSelectedCfg()
    if cfg == nil or self.modeOption == nil then return end
    cfg.mode = FlowOutput.MODES[self.modeOption:getState()] or cfg.mode
    if cfg.mode ~= FlowOutput.MODE_DISTRIBUTE then cfg:clearTargets() end
    self:refreshOutputs()
end

function FlowLinkNetworkFrame:onRateOption()
    local cfg = self:getSelectedCfg()
    if cfg == nil or self.rateOption == nil then return end
    local v = FlowOutput.RATE_PRESETS[self.rateOption:getState()]
    cfg.ratePerHour = (v == false) and nil or v
    self:refreshOutputs()
end

function FlowLinkNetworkFrame:onSplitOption()
    local cfg = self:getSelectedCfg()
    if cfg == nil or self.splitOption == nil then return end
    cfg.splitMode = (self.splitOption:getState() == 2) and FlowOutput.SPLIT_EVEN or FlowOutput.SPLIT_PRIORITY
    self:refreshOutputs()
end

function FlowLinkNetworkFrame:onFrameOpen()
    FlowLinkNetworkFrame:superClass().onFrameOpen(self)
    self:refresh()
end

-- Aktualisiert die Seite auf ihren festen Typ. Wird beim Öffnen UND beim
-- Seitenwechsel (FlowLinkMenu:onPageChange) aufgerufen.
function FlowLinkNetworkFrame:refresh()
    if self.fixedType ~= nil then
        self.typeIndex = self.fixedType
    end
    self.selectedBuildingIndex = 1
    self.selectedOutputIndex = 1
    self:refreshBuildings()
    self:updateButtons()
end

-- ---------------------------------------------------------------------------
-- Netzwerk / Besitz
-- ---------------------------------------------------------------------------

function FlowLinkNetworkFrame:getNetwork()
    return FlowLinkMain ~= nil and FlowLinkMain.network or nil
end

function FlowLinkNetworkFrame:getPlayerFarmId()
    local m = g_currentMission
    if m ~= nil and m.getFarmId ~= nil then
        local id = m:getFarmId()
        if id ~= nil and id ~= 0 then
            return id
        end
    end
    return nil
end

local function nodeMatchesType(node, typeIndex)
    if typeIndex == FlowLinkNetworkFrame.TYPE_PRODUCTION then
        return node.hasProduction == true or node.hasFactory == true
    elseif typeIndex == FlowLinkNetworkFrame.TYPE_SILO then
        -- Ställe tragen intern eine spec_silo (Futter-/Wasser-Storage); sie
        -- gehören ausschließlich unter "Ställe", nicht doppelt unter "Silos".
        return (node.hasSilo == true or node.hasObjectStorage == true
            or node.hasManureHeap == true)
            and not node.hasProduction and not node.hasFactory
            and not node.hasHusbandry and not node.hasHusbandryFood
            and not node.hasHusbandryPallets
    elseif typeIndex == FlowLinkNetworkFrame.TYPE_HUSBANDRY then
        return (node.hasHusbandry == true or node.hasHusbandryFood == true
            or node.hasHusbandryPallets == true)
    end
    return false
end

-- ---------------------------------------------------------------------------
-- Gebäude (links)
-- ---------------------------------------------------------------------------

function FlowLinkNetworkFrame:refreshBuildings()
    self.buildingItems = {}
    local network = self:getNetwork()
    if network ~= nil then
        -- View-Filter: nur aktive ODER nur ausgeblendete Gebäude anzeigen.
        for _, node in ipairs(network:getSortedNodes(self:getPlayerFarmId(), true)) do
            local ignored = network:isIgnored(node:getUniqueId()) == true
            if nodeMatchesType(node, self.typeIndex) and (ignored == (self.showHiddenView == true)) then
                table.insert(self.buildingItems, node)
            end
        end
    end
    table.sort(self.buildingItems, function(a, b)
        return (a:getName() or "") < (b:getName() or "")
    end)
    self:updateViewButton()
    self.selectedBuildingIndex = math.min(self.selectedBuildingIndex, math.max(1, #self.buildingItems))
    if self.buildingList ~= nil then
        self.buildingList:reloadData()
    end
    if self.categoryHeaderText ~= nil then
        self.categoryHeaderText:setText("FlowLink  —  " .. self:getTypeName())
    end
    self:updateTypeHighlight()
    self:refreshOutputs()
end

-- Setzt die Beschriftung des View-Switchers (Aktive ↔ Ausgeblendete).
function FlowLinkNetworkFrame:updateViewButton()
    if self.viewButton == nil then
        return
    end
    local label = self.viewButton:getDescendantByName("label")
    if label ~= nil then
        label:setText(g_i18n:getText(self.showHiddenView and "flowlink_viewHidden" or "flowlink_viewActive"))
    end
end

-- Klick auf den Header-Switcher: zwischen aktiven und ausgeblendeten Gebäuden wechseln.
function FlowLinkNetworkFrame:onToggleHiddenView()
    self.showHiddenView = not self.showHiddenView
    self.selectedBuildingIndex = 1
    self:refreshBuildings()
    self:updateButtons()
end

function FlowLinkNetworkFrame:updateTypeHighlight()
    local texts = { self.typeText1, self.typeText2, self.typeText3 }
    for i, t in ipairs(texts) do
        if t ~= nil then
            if i == self.typeIndex then
                t:setTextColor(1, 1, 1, 1)
            else
                t:setTextColor(0.55, 0.55, 0.55, 1)
            end
        end
    end
end

function FlowLinkNetworkFrame:getTypeName()
    if self.typeIndex == FlowLinkNetworkFrame.TYPE_PRODUCTION then
        return g_i18n:getText("flowlink_type_production")
    elseif self.typeIndex == FlowLinkNetworkFrame.TYPE_SILO then
        return g_i18n:getText("flowlink_type_silo")
    end
    return g_i18n:getText("flowlink_type_husbandry")
end

function FlowLinkNetworkFrame:onCycleType()
    self:setType((self.typeIndex % 3) + 1)
end

function FlowLinkNetworkFrame:getSelectedBuilding()
    return self.buildingItems[self.selectedBuildingIndex]
end

-- Delegate-Callback beider Listen (SmoothListElement ruft
-- delegate:onListSelectionChanged(list, section, index) auf).
function FlowLinkNetworkFrame:onListSelectionChanged(list, section, index)
    if list == self.buildingList then
        if type(index) == "number" then
            self.selectedBuildingIndex = index
        end
        self.selectedOutputIndex = 1
        self:refreshOutputs()
        self:updateButtons()
    elseif list == self.outputList then
        if type(index) == "number" then
            self.selectedOutputIndex = index
        end
        self:updateButtons()
        self:refreshDetailPanel()
        self:refreshTargets()
    elseif list == self.targetList then
        -- Ziel an-/abwählen (Mehrfachauswahl).
        local node = (type(index) == "number") and self.targetItems[index] or nil
        local cfg = self:getSelectedCfg()
        if node ~= nil and cfg ~= nil then
            cfg:toggleTarget(node:getUniqueId())
            if cfg:hasTargets() then cfg.mode = FlowOutput.MODE_DISTRIBUTE end
            self:refreshOutputs()   -- aktualisiert Werte + Häkchen + Panel
        end
    end
end

-- ---------------------------------------------------------------------------
-- Outputs (rechts)
-- ---------------------------------------------------------------------------

function FlowLinkNetworkFrame:refreshOutputs()
    self.outputItems = {}
    local building = self:getSelectedBuilding()
    local network = self:getNetwork()
    if building ~= nil and network ~= nil then
        for _, o in ipairs(building:getOutputs()) do
            table.insert(self.outputItems, {
                fillTypeIndex = o.fillTypeIndex,
                level = o.level,
            })
        end
    end
    self.selectedOutputIndex = math.min(self.selectedOutputIndex, math.max(1, #self.outputItems))
    if self.outputList ~= nil then
        self.outputList:reloadData()
    end
    self:refreshDetailPanel()
    self:refreshTargets()
end

-- Kandidaten-Ziele für das gewählte Gut (kompatible eigene Gebäude). Nur wenn
-- die Ziel-Spalte im XML existiert (3-Spalten-Layout).
function FlowLinkNetworkFrame:refreshTargets()
    if self.targetList == nil then
        return
    end
    self.targetItems = {}
    local building = self:getSelectedBuilding()
    local item = self:getSelectedOutput()
    local network = self:getNetwork()
    if building ~= nil and item ~= nil and network ~= nil then
        local sourceId = building:getUniqueId()
        local ft = item.fillTypeIndex
        for _, node in ipairs(network:getSortedNodes(self:getPlayerFarmId())) do
            if node:getUniqueId() ~= sourceId and node:supportsInput(ft) then
                table.insert(self.targetItems, node)
            end
        end
    end
    self.targetList:reloadData()
end

function FlowLinkNetworkFrame:getSelectedOutput()
    return self.outputItems[self.selectedOutputIndex]
end

-- Füllstand in Litern mit Tausender-Punkten (z.B. 139.048 L). Gehört in die
-- linke Spalte direkt hinter den Gut-Namen (rechte value-Spalte schneidet ab).
local function formatLiters(level)
    local n = math.floor(level or 0)
    local s = tostring(n)
    local grouped = s:reverse():gsub("(%d%d%d)", "%1."):reverse()
    grouped = grouped:gsub("^%.", "")  -- führenden Punkt entfernen
    return grouped .. " L"
end

-- Gut-Name + Füllstand für die LINKE Spalte.
function FlowLinkNetworkFrame:getOutputTitleText(item)
    local name = g_fillTypeManager:getFillTypeTitleByIndex(item.fillTypeIndex) or "?"
    return string.format("%s   %s", name, formatLiters(item.level))
end

-- Text für die rechte Spalte: nur Modus (→ Ziel) + Menge/h — KEIN Füllstand
-- (der steht jetzt links, damit hier nichts mehr abgeschnitten wird).
function FlowLinkNetworkFrame:getOutputValueText(item)
    local building = self:getSelectedBuilding()
    local network = self:getNetwork()
    if building == nil or network == nil then
        return ""
    end
    local cfg = network:getEffectiveConfig(building:getUniqueId(), item.fillTypeIndex)
    local parts = { cfg:getModeTitle() }
    -- Anzahl Ziele knapp anzeigen (Details/Auswahl stehen in der Ziel-Spalte).
    if cfg.mode == FlowOutput.MODE_DISTRIBUTE and cfg:hasTargets() then
        parts[1] = parts[1] .. string.format(" (%d)", #cfg.targetUniqueIds)
    end
    if (cfg.mode == FlowOutput.MODE_DISTRIBUTE or cfg.mode == FlowOutput.MODE_STORE)
        and cfg.ratePerHour ~= nil then
        table.insert(parts, cfg:getRateText())
    end
    return table.concat(parts, " · ")
end

-- ---------------------------------------------------------------------------
-- SmoothList-Datenquelle (eine Quelle für beide Listen, per 'list' getrennt)
-- ---------------------------------------------------------------------------

function FlowLinkNetworkFrame:getNumberOfSections(list)
    return 1
end

function FlowLinkNetworkFrame:getNumberOfItemsInSection(list, section)
    if list == self.buildingList then
        return #self.buildingItems
    elseif list == self.targetList then
        return #self.targetItems
    end
    return #self.outputItems
end

function FlowLinkNetworkFrame:populateCellForItemInSection(list, section, index, cell)
    if list == self.targetList then
        local node = self.targetItems[index]
        if node == nil then return end
        local title = cell:getAttribute("title")
        if title ~= nil then
            local cfg = self:getSelectedCfg()
            local checked = cfg ~= nil and cfg:hasTarget(node:getUniqueId())
            title:setText((checked and "[x]  " or "[  ]  ") .. (node:getName() or "?"))
        end
        return
    end
    if list == self.buildingList then
        local node = self.buildingItems[index]
        if node == nil then return end
        local title = cell:getAttribute("title")
        if title ~= nil then title:setText(node:getName() or "?") end
        local icon = cell:getAttribute("icon")
        if icon ~= nil then
            -- Store-Icon, sonst unser Kategorie-Ersatz-Icon (nie ein fehlendes .dds).
            icon:setImageFilename(node:getIconFilename() or self:getFallbackIcon())
            icon:setVisible(true)
        end
    else
        local item = self.outputItems[index]
        if item == nil then return end
        local title = cell:getAttribute("title")
        if title ~= nil then
            title:setText(self:getOutputTitleText(item))
        end
        local value = cell:getAttribute("value")
        if value ~= nil then value:setText(self:getOutputValueText(item)) end
        local icon = cell:getAttribute("icon")
        if icon ~= nil then
            local ft = g_fillTypeManager:getFillTypeByIndex(item.fillTypeIndex)
            local file = ft and ft.hudOverlayFilename
            -- Fill-Type-Icons sind gültig (Basisspiel/Mod); Engine löst .png->.dds
            -- selbst auf, daher KEIN fileExists-Guard (sonst verschwinden sie).
            if file ~= nil then
                icon:setImageFilename(file); icon:setVisible(true)
            else
                icon:setVisible(false)
            end
        end
    end
end

-- Ersatz-Icon (eigenes Kategorie-Icon), wenn ein Gebäude kein gültiges
-- Store-Bild hat. Verhindert Ladefehler bei fehlenden Mod-.dds.
function FlowLinkNetworkFrame:getFallbackIcon()
    local dir = FlowLinkMain ~= nil and FlowLinkMain.modDirectory or ""
    local rel = "gui/flowlink_production.dds"
    if self.typeIndex == FlowLinkNetworkFrame.TYPE_SILO then
        rel = "gui/flowlink_silo.dds"
    elseif self.typeIndex == FlowLinkNetworkFrame.TYPE_HUSBANDRY then
        rel = "gui/flowlink_animals.dds"
    end
    return Utils.getFilename(rel, dir)
end

-- ---------------------------------------------------------------------------
-- Aktionen
-- ---------------------------------------------------------------------------

function FlowLinkNetworkFrame:setType(typeIndex)
    self.typeIndex = typeIndex
    self.selectedBuildingIndex = 1
    self.selectedOutputIndex = 1
    if self.typePaging ~= nil and self.typePaging.setState ~= nil then
        self.typePaging:setState(typeIndex, true)
    end
    self:refreshBuildings()
    self:updateButtons()
end

function FlowLinkNetworkFrame:onClickTypeProduction()
    self:setType(FlowLinkNetworkFrame.TYPE_PRODUCTION)
end

function FlowLinkNetworkFrame:onClickTypeSilo()
    self:setType(FlowLinkNetworkFrame.TYPE_SILO)
end

function FlowLinkNetworkFrame:onClickTypeHusbandry()
    self:setType(FlowLinkNetworkFrame.TYPE_HUSBANDRY)
end

-- Pfeil-Umschalter (Controller): liest den neuen State.
function FlowLinkNetworkFrame:onClickTypeFilter(state)
    if type(state) == "number" then
        self:setType(state)
    elseif self.typePaging ~= nil and type(self.typePaging.state) == "number" then
        self:setType(self.typePaging.state)
    end
end

function FlowLinkNetworkFrame:onCycleMode()
    local building = self:getSelectedBuilding()
    local item = self:getSelectedOutput()
    local network = self:getNetwork()
    if building == nil or item == nil or network == nil then
        return
    end
    local cfg = network:getOrCreateOutputConfig(building:getUniqueId(), item.fillTypeIndex)
    cfg:cycleMode()
    self:refreshOutputs()
end

function FlowLinkNetworkFrame:onCycleTarget()
    local building = self:getSelectedBuilding()
    local item = self:getSelectedOutput()
    local network = self:getNetwork()
    if building == nil or item == nil or network == nil then
        return
    end
    local ft = item.fillTypeIndex
    local sourceId = building:getUniqueId()

    -- Liste möglicher Ziele: nil (auto) + kompatible Gebäude.
    local targets = { false }  -- false = auto
    for _, node in ipairs(network:getSortedNodes(self:getPlayerFarmId())) do
        if node:getUniqueId() ~= sourceId and node:supportsInput(ft) then
            table.insert(targets, node:getUniqueId())
        end
    end

    local cfg = network:getOrCreateOutputConfig(sourceId, ft)
    -- Einzel-Ziel-Zyklus (auto -> Ziel1 -> Ziel2 -> ...). Multi-Ziel-Auswahl
    -- kommt als eigene GUI; hier bleibt der schnelle Durchlauf für 1 Ziel.
    local cur = (#cfg.targetUniqueIds == 1) and cfg.targetUniqueIds[1] or false
    local idx = 1
    for i, t in ipairs(targets) do
        if t == cur then idx = i break end
    end
    local nextT = targets[(idx % #targets) + 1]
    if nextT == false then
        cfg:clearTargets()
    else
        cfg:setSingleTarget(nextT)
        cfg.mode = FlowOutput.MODE_DISTRIBUTE
    end
    self:refreshOutputs()
end

function FlowLinkNetworkFrame:updateButtons()
    if self.menu == nil then
        return
    end
    local buttons = {}
    if self.menu.backButtonInfo ~= nil then
        table.insert(buttons, self.menu.backButtonInfo)
    end
    local sel = self:getSelectedBuilding()
    local network = self:getNetwork()
    local selIgnored = sel ~= nil and network ~= nil and network:isIgnored(sel:getUniqueId())

    -- Modus/Ziel/Menge nur für AKTIVE Gebäude – ausgeblendete sind nicht änderbar.
    if not selIgnored then
        table.insert(buttons, {
            inputAction = InputAction.MENU_ACCEPT,
            text = g_i18n:getText("flowlink_cycleMode"),
            callback = function() self:onCycleMode() end,
        })
        table.insert(buttons, {
            inputAction = InputAction.MENU_EXTRA_1,
            text = g_i18n:getText("flowlink_cycleTarget"),
            callback = function() self:onCycleTarget() end,
        })
        table.insert(buttons, {
            inputAction = InputAction.MENU_EXTRA_2,
            text = g_i18n:getText("flowlink_cycleRate"),
            callback = function() self:onCycleRate() end,
        })
    end
    table.insert(buttons, {
        inputAction = InputAction.MENU_ACTIVATE,
        text = g_i18n:getText(selIgnored and "flowlink_showBuilding" or "flowlink_ignoreBuilding"),
        callback = function() self:onIgnoreBuilding() end,
    })
    self:setMenuButtonInfo(buttons)
    self:setMenuButtonInfoDirty()
end

-- Schaltet die Ausblendung des gewählten Gebäudes um (persistent). Ausgeblendete
-- bleiben ausgegraut am Listenende sichtbar und werden nicht mehr verteilt.
function FlowLinkNetworkFrame:onIgnoreBuilding()
    local building = self:getSelectedBuilding()
    local network = self:getNetwork()
    if building == nil or network == nil then
        return
    end
    local id = building:getUniqueId()
    network:setIgnored(id, building:getName(), not network:isIgnored(id))
    self:refreshBuildings()
    self:updateButtons()
end

function FlowLinkNetworkFrame:onCycleRate()
    local building = self:getSelectedBuilding()
    local item = self:getSelectedOutput()
    local network = self:getNetwork()
    if building == nil or item == nil or network == nil then
        return
    end
    local cfg = network:getOrCreateOutputConfig(building:getUniqueId(), item.fillTypeIndex)
    cfg:cycleRate()
    self:refreshOutputs()
end
