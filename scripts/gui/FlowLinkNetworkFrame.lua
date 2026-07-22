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
    if cfg.mode == FlowOutput.MODE_DISTRIBUTE and cfg:hasTargets() then
        local n = #cfg.targetUniqueIds
        if n == 1 then
            local target = network:getNodeByUniqueId(cfg.targetUniqueIds[1])
            parts[1] = parts[1] .. " -> " .. (target and target:getName() or "?")
        else
            -- mehrere Ziele: Anzahl + Aufteilungsmodus
            parts[1] = parts[1] .. string.format(" -> %d Ziele (%s)", n, cfg:getSplitModeTitle())
        end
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
    end
    return #self.outputItems
end

function FlowLinkNetworkFrame:populateCellForItemInSection(list, section, index, cell)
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
