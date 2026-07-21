--
-- FlowOutput
--
-- Konfiguration EINES Outputs eines Gebäudes (Hybrid-Modell, angelehnt an
-- Distribution Redux): pro (Node, Fill-Type) ein Modus und optional ein
-- fest gepinntes Ziel.
--
--   Behalten (HOLD)      – nichts tun
--   Verteilen (DISTRIBUTE) – an Bedarf liefern; gepinntes Ziel oder nächstes
--   Verkaufen (SELL)     – Direktverkauf (Produktionen nativ)
--   Lagern (STORE)       – Überschuss in Silos schieben
--   Verwerfen (DISCARD)  – ersatzlos entfernen (für Güter ohne Marktwert, z.B.
--                          Schmutzwasser); kein Geld, keine Verkaufsstelle nötig
--

FlowOutput = {}
local FlowOutput_mt = { __index = FlowOutput }

FlowOutput.MODE_HOLD = "hold"
FlowOutput.MODE_DISTRIBUTE = "distribute"
FlowOutput.MODE_SELL = "sell"
FlowOutput.MODE_STORE = "store"
FlowOutput.MODE_DISCARD = "discard"

FlowOutput.MODES = {
    FlowOutput.MODE_HOLD,
    FlowOutput.MODE_DISTRIBUTE,
    FlowOutput.MODE_SELL,
    FlowOutput.MODE_STORE,
    FlowOutput.MODE_DISCARD,
}

-- l10n-Schlüssel je Modus (für die UI).
FlowOutput.MODE_L10N = {
    hold = "flowlink_mode_hold",
    distribute = "flowlink_mode_distribute",
    sell = "flowlink_mode_sell",
    store = "flowlink_mode_store",
    discard = "flowlink_mode_discard",
}

function FlowOutput.makeKey(nodeUniqueId, fillTypeIndex)
    local ftName = g_fillTypeManager:getFillTypeNameByIndex(fillTypeIndex) or tostring(fillTypeIndex)
    return tostring(nodeUniqueId) .. "|" .. ftName
end

-- Raten-Voreinstellungen in Liter/Stunde (false = unbegrenzt).
FlowOutput.RATE_PRESETS = { false, 100, 250, 500, 1000, 2000, 5000, 10000, 25000 }

function FlowOutput.new(nodeUniqueId, fillTypeIndex)
    local self = setmetatable({}, FlowOutput_mt)
    self.nodeUniqueId = nodeUniqueId
    self.fillTypeIndex = fillTypeIndex
    self.mode = FlowOutput.MODE_HOLD
    self.targetUniqueId = nil  -- optional gepinntes Ziel (nur bei DISTRIBUTE)
    self.ratePerHour = nil     -- max Liter/Stunde (nil = unbegrenzt)
    -- Laufzeit-Statistik (nicht gespeichert)
    self.lastMovedLiters = 0
    return self
end

function FlowOutput:getRateText()
    return self.ratePerHour and string.format("%d L/h", self.ratePerHour)
        or g_i18n:getText("flowlink_rateUnlimited")
end

function FlowOutput:cycleRate()
    local presets = FlowOutput.RATE_PRESETS
    local idx = 1
    for i, v in ipairs(presets) do
        local val = (v == false) and nil or v
        if val == self.ratePerHour then idx = i break end
    end
    local nv = presets[(idx % #presets) + 1]
    self.ratePerHour = (nv == false) and nil or nv
end

function FlowOutput:getKey()
    return FlowOutput.makeKey(self.nodeUniqueId, self.fillTypeIndex)
end

function FlowOutput:getModeTitle()
    return g_i18n:getText(FlowOutput.MODE_L10N[self.mode] or "flowlink_mode_hold")
end

-- Modus zyklisch weiterschalten (für Konsole/Fallback).
function FlowOutput:cycleMode()
    local idx = 1
    for i, m in ipairs(FlowOutput.MODES) do
        if m == self.mode then idx = i break end
    end
    self.mode = FlowOutput.MODES[(idx % #FlowOutput.MODES) + 1]
    if self.mode ~= FlowOutput.MODE_DISTRIBUTE then
        self.targetUniqueId = nil
    end
end

function FlowOutput:saveToXMLFile(xmlFile, key)
    xmlFile:setString(key .. "#source", self.nodeUniqueId)
    local ftName = g_fillTypeManager:getFillTypeNameByIndex(self.fillTypeIndex)
    xmlFile:setString(key .. "#fillType", ftName or "UNKNOWN")
    xmlFile:setString(key .. "#mode", self.mode)
    if self.targetUniqueId ~= nil then
        xmlFile:setString(key .. "#target", self.targetUniqueId)
    end
    if self.ratePerHour ~= nil then
        xmlFile:setFloat(key .. "#ratePerHour", self.ratePerHour)
    end
end

function FlowOutput.loadFromXMLFile(xmlFile, key)
    local source = xmlFile:getString(key .. "#source")
    local ftName = xmlFile:getString(key .. "#fillType")
    if source == nil or ftName == nil then
        return nil
    end
    local fillTypeIndex = g_fillTypeManager:getFillTypeIndexByName(ftName)
    if fillTypeIndex == nil then
        return nil
    end
    local self = FlowOutput.new(source, fillTypeIndex)
    self.mode = xmlFile:getString(key .. "#mode", FlowOutput.MODE_HOLD)
    self.targetUniqueId = xmlFile:getString(key .. "#target")
    self.ratePerHour = xmlFile:getFloat(key .. "#ratePerHour")  -- nil wenn nicht gesetzt
    return self
end
