--
-- FlowSettings
--
-- Globale Einstellungen für FlowLink. Werte sind zur Laufzeit veränderbar
-- (später über das Settings-Panel) und werden mit dem Netzwerk gespeichert.
--

FlowSettings = {}

-- Transfergebühr pro transportiertem Liter (0 = kostenlos).
FlowSettings.DEFAULT_FEE_PER_LITER = 0.02

-- Standard-Durchsatz einer neuen Verbindung in Liter pro Stunde.
-- nil bedeutet unbegrenzt (so viel wie Quelle hergibt / Ziel aufnimmt).
FlowSettings.DEFAULT_RATE_PER_HOUR = nil

function FlowSettings.new()
    local self = setmetatable({}, { __index = FlowSettings })
    self.feePerLiter = FlowSettings.DEFAULT_FEE_PER_LITER
    self.defaultRatePerHour = FlowSettings.DEFAULT_RATE_PER_HOUR
    return self
end

function FlowSettings:saveToXMLFile(xmlFile, key)
    xmlFile:setFloat(key .. "#feePerLiter", self.feePerLiter or 0)
    if self.defaultRatePerHour ~= nil then
        xmlFile:setFloat(key .. "#defaultRatePerHour", self.defaultRatePerHour)
    end
end

function FlowSettings:loadFromXMLFile(xmlFile, key)
    self.feePerLiter = xmlFile:getFloat(key .. "#feePerLiter", self.feePerLiter)
    self.defaultRatePerHour = xmlFile:getFloat(key .. "#defaultRatePerHour", self.defaultRatePerHour)
end
