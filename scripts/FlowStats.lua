--
-- FlowStats
--
-- Erfassungsschicht für FlowLink. Hängt am FlowNetwork (network.stats) und wird
-- im stündlichen Tick server-autoritativ gefüttert (bewegt / verkauft / verworfen
-- + Geldflüsse Erlöse / Gebühren / Wasser). Liefert Aggregate für die Statistik-
-- Seite und wird mit dem Netzwerk in FlowLink.xml gespeichert.
--
-- Persistenz: NUR setFloat/setInt/setString (kein Schema nötig); setValue/getValue
-- würde ohne registriertes Schema still verpuffen.
--

FlowStats = {}
local FlowStats_mt = { __index = FlowStats }

FlowStats.HOURS = 24   -- Länge des Stunden-Rings (24h-Durchsatz)
FlowStats.DAYS = 7     -- Länge des Tages-Rings

local function newFtBucket()
    return { moved = 0, sold = 0, discarded = 0, revenue = 0, fees = 0 }
end

local function newNodeBucket()
    return { moved = 0, sold = 0, discarded = 0 }
end

function FlowStats.new()
    local self = setmetatable({}, FlowStats_mt)
    self.perFillType = {}   -- ftIndex   -> FtBucket (Lebenszeit)
    self.perNode = {}       -- uniqueId  -> NodeBucket (Laufzeit; nicht gespeichert)
    self.totals = { moved = 0, sold = 0, discarded = 0, revenue = 0, fees = 0, waterCost = 0 }
    self.hourly = {}        -- Ring: bewegter Durchsatz je Stunde
    self.daily = {}         -- Ring: { moved, net } je abgeschlossenem Tag
    self.hourAccum = 0      -- Durchsatz der laufenden Stunde
    self.dayMoved = 0       -- Durchsatz des laufenden Tages
    self.dayNet = 0         -- Netto (Erlöse-Gebühren-Wasser) des laufenden Tages
    self.lastDay = nil      -- zuletzt gesehener Spieltag (für Tageswechsel)
    for i = 1, FlowStats.HOURS do self.hourly[i] = 0 end
    for i = 1, FlowStats.DAYS do self.daily[i] = { moved = 0, net = 0 } end
    return self
end

function FlowStats:getFtBucket(ft)
    local b = self.perFillType[ft]
    if b == nil then
        b = newFtBucket()
        self.perFillType[ft] = b
    end
    return b
end

function FlowStats:getNodeBucket(id)
    if id == nil then
        return nil
    end
    local b = self.perNode[id]
    if b == nil then
        b = newNodeBucket()
        self.perNode[id] = b
    end
    return b
end

-- ---------------------------------------------------------------------------
-- Buchungen (aus FlowNetwork:tick/transfer/sell/discard)
-- ---------------------------------------------------------------------------

function FlowStats:addThroughput(liters)
    self.hourAccum = self.hourAccum + liters
    self.dayMoved = self.dayMoved + liters
end

function FlowStats:recordMoved(ft, nodeId, liters)
    if liters == nil or liters <= 0 then return end
    self:getFtBucket(ft).moved = self:getFtBucket(ft).moved + liters
    local n = self:getNodeBucket(nodeId)
    if n ~= nil then n.moved = n.moved + liters end
    self.totals.moved = self.totals.moved + liters
    self:addThroughput(liters)
end

function FlowStats:recordSold(ft, nodeId, liters, money)
    if liters == nil or liters <= 0 then return end
    money = money or 0
    local b = self:getFtBucket(ft)
    b.sold = b.sold + liters
    b.revenue = b.revenue + money
    local n = self:getNodeBucket(nodeId)
    if n ~= nil then n.sold = n.sold + liters end
    self.totals.sold = self.totals.sold + liters
    self.totals.revenue = self.totals.revenue + money
    self:addThroughput(liters)
    self.dayNet = self.dayNet + money
end

function FlowStats:recordDiscarded(ft, nodeId, liters)
    if liters == nil or liters <= 0 then return end
    self:getFtBucket(ft).discarded = self:getFtBucket(ft).discarded + liters
    local n = self:getNodeBucket(nodeId)
    if n ~= nil then n.discarded = n.discarded + liters end
    self.totals.discarded = self.totals.discarded + liters
    self:addThroughput(liters)
end

function FlowStats:recordFee(ft, money)
    if money == nil or money <= 0 then return end
    self.totals.fees = self.totals.fees + money
    if ft ~= nil then
        self:getFtBucket(ft).fees = self:getFtBucket(ft).fees + money
    end
    self.dayNet = self.dayNet - money
end

function FlowStats:recordWaterCost(money)
    if money == nil or money <= 0 then return end
    self.totals.waterCost = self.totals.waterCost + money
    self.dayNet = self.dayNet - money
end

function FlowStats:getCurrentDay()
    local env = g_currentMission and g_currentMission.environment
    if env == nil then return nil end
    return env.currentDay or env.currentMonotonicDay
end

-- Am Tick-Ende: Stundensumme in den Ring schieben; bei Tageswechsel den Tag rollen.
function FlowStats:onTickEnd()
    table.insert(self.hourly, self.hourAccum)
    while #self.hourly > FlowStats.HOURS do
        table.remove(self.hourly, 1)
    end
    self.hourAccum = 0

    local day = self:getCurrentDay()
    if self.lastDay == nil then
        self.lastDay = day
    elseif day ~= nil and day ~= self.lastDay then
        table.insert(self.daily, { moved = self.dayMoved, net = self.dayNet })
        while #self.daily > FlowStats.DAYS do
            table.remove(self.daily, 1)
        end
        self.dayMoved = 0
        self.dayNet = 0
        self.lastDay = day
    end
end

function FlowStats:reset()
    self.perFillType = {}
    self.perNode = {}
    self.totals = { moved = 0, sold = 0, discarded = 0, revenue = 0, fees = 0, waterCost = 0 }
    self.hourly = {}
    self.daily = {}
    self.hourAccum = 0
    self.dayMoved = 0
    self.dayNet = 0
    -- lastDay bewusst behalten, damit ein direkt folgender Tageswechsel korrekt rollt.
    for i = 1, FlowStats.HOURS do self.hourly[i] = 0 end
    for i = 1, FlowStats.DAYS do self.daily[i] = { moved = 0, net = 0 } end
end

-- ---------------------------------------------------------------------------
-- Abfragen (für GUI / Konsole)
-- ---------------------------------------------------------------------------

function FlowStats:getTotals()
    local t = self.totals
    return {
        moved = t.moved, sold = t.sold, discarded = t.discarded,
        revenue = t.revenue, fees = t.fees, waterCost = t.waterCost,
        net = t.revenue - t.fees - t.waterCost,
    }
end

-- Zeilen je Fill-Type, sortiert nach Gesamt-Durchsatz (bewegt+verkauft+verworfen).
function FlowStats:getFillTypeRows()
    local rows = {}
    for ft, b in pairs(self.perFillType) do
        table.insert(rows, {
            fillTypeIndex = ft,
            moved = b.moved, sold = b.sold, discarded = b.discarded,
            revenue = b.revenue, fees = b.fees,
            total = b.moved + b.sold + b.discarded,
        })
    end
    table.sort(rows, function(a, b) return a.total > b.total end)
    return rows
end

function FlowStats:getHourlySeries()
    local s = {}
    for i = 1, FlowStats.HOURS do
        s[i] = self.hourly[i] or 0
    end
    return s
end

-- Durchschnitt + Spitze der letzten 24h (für die KPI-Zeile).
function FlowStats:getHourlyStats()
    local sum, peak = 0, 0
    for _, v in ipairs(self.hourly) do
        sum = sum + v
        if v > peak then peak = v end
    end
    local n = #self.hourly
    return (n > 0 and sum / n or 0), peak
end

-- Aktivste Gebäude (nur Laufzeit), sortiert nach Gesamt-Durchsatz.
function FlowStats:getTopNodes(limit)
    local rows = {}
    for id, b in pairs(self.perNode) do
        table.insert(rows, { uniqueId = id, total = b.moved + b.sold + b.discarded })
    end
    table.sort(rows, function(a, b) return a.total > b.total end)
    if limit ~= nil then
        while #rows > limit do table.remove(rows) end
    end
    return rows
end

-- ---------------------------------------------------------------------------
-- Persistenz
-- ---------------------------------------------------------------------------

function FlowStats:saveToXMLFile(xmlFile, key)
    local t = self.totals
    xmlFile:setFloat(key .. ".totals#moved", t.moved)
    xmlFile:setFloat(key .. ".totals#sold", t.sold)
    xmlFile:setFloat(key .. ".totals#discarded", t.discarded)
    xmlFile:setFloat(key .. ".totals#revenue", t.revenue)
    xmlFile:setFloat(key .. ".totals#fees", t.fees)
    xmlFile:setFloat(key .. ".totals#waterCost", t.waterCost)
    xmlFile:setFloat(key .. ".totals#dayMoved", self.dayMoved)
    xmlFile:setFloat(key .. ".totals#dayNet", self.dayNet)
    if self.lastDay ~= nil then
        xmlFile:setInt(key .. ".totals#lastDay", self.lastDay)
    end

    local i = 0
    for ft, b in pairs(self.perFillType) do
        local ftName = g_fillTypeManager:getFillTypeNameByIndex(ft)
        if ftName ~= nil then
            local k = string.format("%s.fillType(%d)", key, i)
            xmlFile:setString(k .. "#name", ftName)
            xmlFile:setFloat(k .. "#moved", b.moved)
            xmlFile:setFloat(k .. "#sold", b.sold)
            xmlFile:setFloat(k .. "#discarded", b.discarded)
            xmlFile:setFloat(k .. "#revenue", b.revenue)
            xmlFile:setFloat(k .. "#fees", b.fees)
            i = i + 1
        end
    end

    xmlFile:setString(key .. ".hourly#values", table.concat(self.hourly, "|"))

    local j = 0
    for _, d in ipairs(self.daily) do
        local k = string.format("%s.daily.d(%d)", key, j)
        xmlFile:setFloat(k .. "#moved", d.moved or 0)
        xmlFile:setFloat(k .. "#net", d.net or 0)
        j = j + 1
    end
end

function FlowStats:loadFromXMLFile(xmlFile, key)
    local t = self.totals
    t.moved = xmlFile:getFloat(key .. ".totals#moved", 0)
    t.sold = xmlFile:getFloat(key .. ".totals#sold", 0)
    t.discarded = xmlFile:getFloat(key .. ".totals#discarded", 0)
    t.revenue = xmlFile:getFloat(key .. ".totals#revenue", 0)
    t.fees = xmlFile:getFloat(key .. ".totals#fees", 0)
    t.waterCost = xmlFile:getFloat(key .. ".totals#waterCost", 0)
    self.dayMoved = xmlFile:getFloat(key .. ".totals#dayMoved", 0)
    self.dayNet = xmlFile:getFloat(key .. ".totals#dayNet", 0)
    self.lastDay = xmlFile:getInt(key .. ".totals#lastDay")  -- nil, wenn nie gespeichert

    self.perFillType = {}
    xmlFile:iterate(key .. ".fillType", function(_, k)
        local name = xmlFile:getString(k .. "#name")
        local ft = name and g_fillTypeManager:getFillTypeIndexByName(name)
        if ft ~= nil then
            self.perFillType[ft] = {
                moved = xmlFile:getFloat(k .. "#moved", 0),
                sold = xmlFile:getFloat(k .. "#sold", 0),
                discarded = xmlFile:getFloat(k .. "#discarded", 0),
                revenue = xmlFile:getFloat(k .. "#revenue", 0),
                fees = xmlFile:getFloat(k .. "#fees", 0),
            }
        end
    end)

    local hv = xmlFile:getString(key .. ".hourly#values")
    if hv ~= nil and hv ~= "" then
        self.hourly = {}
        for v in hv:gmatch("[^|]+") do
            table.insert(self.hourly, tonumber(v) or 0)
        end
        while #self.hourly > FlowStats.HOURS do table.remove(self.hourly, 1) end
        while #self.hourly < FlowStats.HOURS do table.insert(self.hourly, 1, 0) end
    end

    self.daily = {}
    xmlFile:iterate(key .. ".daily.d", function(_, k)
        table.insert(self.daily, {
            moved = xmlFile:getFloat(k .. "#moved", 0),
            net = xmlFile:getFloat(k .. "#net", 0),
        })
    end)
    while #self.daily > FlowStats.DAYS do table.remove(self.daily, 1) end
    while #self.daily < FlowStats.DAYS do table.insert(self.daily, 1, { moved = 0, net = 0 }) end
end
