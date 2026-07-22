--
-- FlowLinkStatsFrame
--
-- Die Statistik-Seite (eigene Page). Links eine SmoothList der bewegten Güter
-- (Durchsatz + Inline-Balken), rechts ein statisches KPI-Panel (Summen, Netto,
-- 24h-Durchsatz, Detail des gewählten Guts). Bewusst OHNE eigenes draw()/Overlay
-- und ohne 2. Liste -> list-sicher (siehe CLAUDE.md Stack-Overflow-Falle).
--

FlowLinkStatsFrame = {}
local FlowLinkStatsFrame_mt = Class(FlowLinkStatsFrame, TabbedMenuFrameElement)

function FlowLinkStatsFrame.new(target, mt)
    local self = TabbedMenuFrameElement.new(target, mt or FlowLinkStatsFrame_mt)
    self.rows = {}
    self.maxTotal = 0
    self.selectedIndex = 1
    return self
end

function FlowLinkStatsFrame.setupGui(modDirectory)
    local frame = FlowLinkStatsFrame.new()
    g_gui:loadGui(
        Utils.getFilename("scripts/gui/FlowLinkPageStats.xml", modDirectory),
        "flowLinkPageStats", frame, true)
    return frame
end

function FlowLinkStatsFrame:initialize(menu)
    self.menu = menu
    self.barImage = Utils.getFilename("gui/flowlink_bar.dds",
        FlowLinkMain ~= nil and FlowLinkMain.modDirectory or "")
end

function FlowLinkStatsFrame:onGuiSetupFinished()
    FlowLinkStatsFrame:superClass().onGuiSetupFinished(self)
    if self.fillTypeList ~= nil then
        self.fillTypeList:setDataSource(self)
        self.fillTypeList:setDelegate(self)
    end
    if self.leftColumnHeader ~= nil then
        self.leftColumnHeader:setText(g_i18n:getText("flowlink_stats_colGood"))
    end
    if self.rightColumnHeader ~= nil then
        self.rightColumnHeader:setText(g_i18n:getText("flowlink_stats_colOverview"))
    end
end

function FlowLinkStatsFrame:onFrameOpen()
    FlowLinkStatsFrame:superClass().onFrameOpen(self)
    self:refresh()
end

-- ---------------------------------------------------------------------------
-- Zugriff / Formatierung
-- ---------------------------------------------------------------------------

function FlowLinkStatsFrame:getStats()
    return FlowLinkMain ~= nil and FlowLinkMain.network ~= nil
        and FlowLinkMain.network.stats or nil
end

local function group(n)
    local s = tostring(math.floor((n or 0) + 0.5))
    local grouped = s:reverse():gsub("(%d%d%d)", "%1."):reverse()
    return (grouped:gsub("^%.", ""))
end

local function fmtL(v)
    return group(v) .. " L"
end

local function fmtMoney(v)
    local sym = ""
    if g_i18n ~= nil and g_i18n.getCurrencySymbol ~= nil then
        local ok, s = pcall(function() return g_i18n:getCurrencySymbol(true) end)
        if ok and type(s) == "string" then sym = " " .. s end
    end
    return group(v) .. sym
end

-- ---------------------------------------------------------------------------
-- Aufbau / Aktualisierung
-- ---------------------------------------------------------------------------

function FlowLinkStatsFrame:refresh()
    if self.categoryHeaderText ~= nil then
        self.categoryHeaderText:setText("FlowLink  —  " .. g_i18n:getText("flowlink_stats"))
    end

    self.rows = {}
    self.maxTotal = 0
    local stats = self:getStats()
    if stats ~= nil then
        self.rows = stats:getFillTypeRows()
        if self.rows[1] ~= nil then
            self.maxTotal = self.rows[1].total or 0
        end
    end
    self.selectedIndex = math.min(self.selectedIndex, math.max(1, #self.rows))

    if self.fillTypeList ~= nil then
        self.fillTypeList:reloadData()
    end
    self:updateTotals()
    self:updateSelected()
    self:updateGraph()
    self:updateButtons()
end

function FlowLinkStatsFrame:updateButtons()
    local buttons = {}
    if self.menu ~= nil and self.menu.backButtonInfo ~= nil then
        table.insert(buttons, self.menu.backButtonInfo)
    end
    table.insert(buttons, {
        inputAction = InputAction.MENU_ACTIVATE,
        text = g_i18n:getText("flowlink_statsReset"),
        callback = function() self:onResetStats() end,
    })
    self:setMenuButtonInfo(buttons)
    self:setMenuButtonInfoDirty()
end

local function setLine(el, label, value)
    if el ~= nil then
        el:setText(g_i18n:getText(label) .. ":  " .. value)
    end
end

function FlowLinkStatsFrame:updateTotals()
    if self.totalsHeading ~= nil then
        self.totalsHeading:setText(g_i18n:getText("flowlink_stats_totals"))
    end
    local stats = self:getStats()
    if stats == nil then
        return
    end
    local t = stats:getTotals()
    setLine(self.statNet, "flowlink_stats_net", fmtMoney(t.net))
    setLine(self.statMoved, "flowlink_stats_moved", fmtL(t.moved))
    setLine(self.statSold, "flowlink_stats_sold", fmtL(t.sold))
    setLine(self.statDiscarded, "flowlink_stats_discarded", fmtL(t.discarded))
    setLine(self.statFees, "flowlink_stats_fees", fmtMoney(t.fees))
    setLine(self.statWater, "flowlink_stats_water", fmtMoney(t.waterCost))
end

-- 24h-Durchsatz als Balkengraph (BoxLayout, unten ausgerichtet). Balken werden
-- statisch in der XML angelegt; hier nur Höhe/Farbe/Bild je Stunde gesetzt.
function FlowLinkStatsFrame:updateGraph()
    if self.graphHeading ~= nil then
        self.graphHeading:setText(g_i18n:getText("flowlink_stats_graph24h"))
    end
    local stats = self:getStats()
    local bars = (self.sparkBox ~= nil and self.sparkBox.elements) or {}
    if stats == nil or #bars == 0 then
        return
    end
    local series = stats:getHourlySeries()
    local avg, peak = stats:getHourlyStats()
    local maxH = (self.sparkBox.size ~= nil and self.sparkBox.size[2]) or 0.1
    local denom = (peak > 0) and peak or 1
    for i, bar in ipairs(bars) do
        local share = (series[i] or 0) / denom
        bar:setImageFilename(self.barImage)
        bar:setImageColor(1, 0.32, 0.72, 0.42)
        bar:setSize(bar.size[1], math.max((g_pixelSizeY or 0.001) * 2, share * maxH))
    end
    self.sparkBox:invalidateLayout()
    if self.graphCaption ~= nil then
        self.graphCaption:setText(string.format("%s %s/h  ·  %s %s/h",
            g_i18n:getText("flowlink_stats_last24h"), fmtL(avg),
            g_i18n:getText("flowlink_stats_peak"), fmtL(peak)))
    end
end

function FlowLinkStatsFrame:updateSelected()
    local item = self.rows[self.selectedIndex]
    if self.selHeading ~= nil then
        if item ~= nil then
            self.selHeading:setText(g_fillTypeManager:getFillTypeTitleByIndex(item.fillTypeIndex) or "?")
        else
            self.selHeading:setText(g_i18n:getText("flowlink_stats_noData"))
        end
    end
    local moved, sold, discarded, revenue = "-", "-", "-", "-"
    if item ~= nil then
        moved, sold = fmtL(item.moved), fmtL(item.sold)
        discarded, revenue = fmtL(item.discarded), fmtMoney(item.revenue)
    end
    setLine(self.selMoved, "flowlink_stats_moved", moved)
    setLine(self.selSold, "flowlink_stats_sold", sold)
    setLine(self.selDiscarded, "flowlink_stats_discarded", discarded)
    setLine(self.selRevenue, "flowlink_stats_revenue", revenue)
end

function FlowLinkStatsFrame:onResetStats()
    local stats = self:getStats()
    if stats ~= nil then
        stats:reset()
        self.selectedIndex = 1
        self:refresh()
    end
end

-- ---------------------------------------------------------------------------
-- SmoothList-Datenquelle / Delegate
-- ---------------------------------------------------------------------------

function FlowLinkStatsFrame:getNumberOfSections(list)
    return 1
end

function FlowLinkStatsFrame:getNumberOfItemsInSection(list, section)
    return #self.rows
end

local function barColor(item)
    if item.discarded >= item.moved and item.discarded >= item.sold then
        return 0.85, 0.36, 0.30   -- überwiegend verworfen -> rot
    elseif item.sold > item.moved then
        return 0.30, 0.60, 0.90   -- überwiegend verkauft -> blau
    end
    return 0.32, 0.72, 0.42       -- überwiegend bewegt -> grün
end

function FlowLinkStatsFrame:populateCellForItemInSection(list, section, index, cell)
    local item = self.rows[index]
    if item == nil then
        return
    end
    local title = cell:getAttribute("title")
    if title ~= nil then
        title:setText(g_fillTypeManager:getFillTypeTitleByIndex(item.fillTypeIndex) or "?")
    end
    local value = cell:getAttribute("value")
    if value ~= nil then
        value:setText(fmtL(item.total))
    end
    local icon = cell:getAttribute("icon")
    if icon ~= nil then
        local ft = g_fillTypeManager:getFillTypeByIndex(item.fillTypeIndex)
        local file = ft and ft.hudOverlayFilename
        if file ~= nil then
            icon:setImageFilename(file); icon:setVisible(true)
        else
            icon:setVisible(false)
        end
    end
    local bar = cell:getAttribute("bar")
    if bar ~= nil then
        -- Design-Breite einmalig merken (Zellen werden recycelt -> sonst schrumpft
        -- der Balken bei jeder Wiederverwendung weiter).
        if bar._flMaxW == nil then
            bar._flMaxW = bar.size[1]
        end
        local maxTotal = (self.maxTotal ~= nil and self.maxTotal > 0) and self.maxTotal or 1
        local share = (item.total or 0) / maxTotal
        bar:setImageFilename(self.barImage)
        bar:setImageColor(1, barColor(item))
        bar:setSize(math.max(g_pixelSizeX * 2, share * bar._flMaxW), bar.size[2])
        bar:setVisible((item.total or 0) > 0)
    end
end

function FlowLinkStatsFrame:onListSelectionChanged(list, section, index)
    if type(index) == "number" then
        self.selectedIndex = index
    end
    self:updateSelected()
end
