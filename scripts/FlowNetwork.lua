--
-- FlowNetwork
--
-- Zentraler Manager (Hybrid-Modell). Hält pro Gebäude-Output eine
-- Konfiguration (FlowOutput: Modus + optional gepinntes Ziel) und verteilt
-- stündlich (server-autoritativ) Güter nach Bedarf & Nähe.
--

FlowNetwork = {}
local FlowNetwork_mt = { __index = FlowNetwork }

FlowNetwork.XML_ROOT = "flowLink"

function FlowNetwork.new()
    local self = setmetatable({}, FlowNetwork_mt)
    self.settings = FlowSettings.new()
    self.outputs = {}       -- key (nodeId|fillType) -> FlowOutput
    self.ignoredNodes = {}  -- uniqueId -> Anzeigename (komplett ausgeblendet)
    self.stats = FlowStats.new()  -- Erfassungsschicht (Statistik-Seite)
    return self
end

-- Ignorierte Gebäude (z.B. fremde/Dorf-Gebäude, die die Map dir zugeordnet hat)
-- werden nirgends mehr angefasst: nicht gelistet, kein Ziel, kein Tick.
function FlowNetwork:isIgnored(uniqueId)
    return uniqueId ~= nil and self.ignoredNodes[uniqueId] ~= nil
end

function FlowNetwork:setIgnored(uniqueId, name, ignored)
    if uniqueId == nil then
        return
    end
    self.ignoredNodes[uniqueId] = ignored and (name or "?") or nil
end

-- ---------------------------------------------------------------------------
-- Node-Zugriff
-- ---------------------------------------------------------------------------

-- includeIgnored=true nur für die GUI-Anzeige (damit man Ausgeblendete wieder
-- einblenden kann); Tick/Ziele nutzen die Default-Variante OHNE Ignorierte.
function FlowNetwork:buildNodeMap(includeIgnored)
    local map = {}
    local mission = g_currentMission
    if mission == nil or mission.placeableSystem == nil then
        return map
    end
    for _, placeable in ipairs(mission.placeableSystem.placeables) do
        local node = FlowNode.tryCreate(placeable)
        if node ~= nil then
            local id = node:getUniqueId()
            if id ~= nil and (includeIgnored or not self:isIgnored(id)) then
                map[id] = node
            end
        end
    end
    return map
end

function FlowNetwork:getAllNodes(farmId, includeIgnored)
    local nodes = {}
    for _, node in pairs(self:buildNodeMap(includeIgnored)) do
        if farmId == nil or node:getFarmId() == farmId then
            table.insert(nodes, node)
        end
    end
    return nodes
end

-- Sortierung: Ausgeblendete ans Ende, sonst nach UniqueId.
function FlowNetwork:getSortedNodes(farmId, includeIgnored)
    local nodes = self:getAllNodes(farmId, includeIgnored)
    table.sort(nodes, function(a, b)
        local ai, bi = self:isIgnored(a:getUniqueId()), self:isIgnored(b:getUniqueId())
        if ai ~= bi then
            return not ai   -- nicht-ignorierte zuerst
        end
        return tostring(a:getUniqueId()) < tostring(b:getUniqueId())
    end)
    return nodes
end

function FlowNetwork:getNodeByUniqueId(uniqueId)
    return self:buildNodeMap(true)[uniqueId]
end

-- ---------------------------------------------------------------------------
-- Output-Konfigurationen
-- ---------------------------------------------------------------------------

function FlowNetwork:getOutputConfig(nodeUniqueId, fillTypeIndex)
    return self.outputs[FlowOutput.makeKey(nodeUniqueId, fillTypeIndex)]
end

-- Liefert die Konfig oder eine frische Default-Konfig (ohne sie zu speichern).
function FlowNetwork:getEffectiveConfig(nodeUniqueId, fillTypeIndex)
    return self:getOutputConfig(nodeUniqueId, fillTypeIndex)
        or FlowOutput.new(nodeUniqueId, fillTypeIndex)
end

function FlowNetwork:getOrCreateOutputConfig(nodeUniqueId, fillTypeIndex)
    local key = FlowOutput.makeKey(nodeUniqueId, fillTypeIndex)
    local o = self.outputs[key]
    if o == nil then
        o = FlowOutput.new(nodeUniqueId, fillTypeIndex)
        o.ratePerHour = self.settings.defaultRatePerHour
        self.outputs[key] = o
    end
    return o
end

function FlowNetwork:setMode(nodeUniqueId, fillTypeIndex, mode)
    local o = self:getOrCreateOutputConfig(nodeUniqueId, fillTypeIndex)
    o.mode = mode
    if mode ~= FlowOutput.MODE_DISTRIBUTE then
        o:clearTargets()
    end
    return o
end

function FlowNetwork:setTarget(nodeUniqueId, fillTypeIndex, targetUniqueId)
    local o = self:getOrCreateOutputConfig(nodeUniqueId, fillTypeIndex)
    o:setSingleTarget(targetUniqueId)
    o.mode = FlowOutput.MODE_DISTRIBUTE
    return o
end

function FlowNetwork:countConfigured()
    local n = 0
    for _ in pairs(self.outputs) do
        n = n + 1
    end
    return n
end

-- ---------------------------------------------------------------------------
-- Verteil-Tick (stündlich, nur Server)
-- ---------------------------------------------------------------------------

function FlowNetwork:tick()
    local mission = g_currentMission
    if mission == nil or not mission:getIsServer() then
        return
    end

    local nodeMap = self:buildNodeMap()
    local feePerLiter = self.settings.feePerLiter or 0

    -- Automatik-Vorlauf: jede Produktion, die in FlowLink konfiguriert ist
    -- (= Teil einer Kette), einschalten + bewässern, damit sie ihr vorhandenes
    -- Material auch OHNE frischen Nachschub verarbeitet (z.B. Wolle waschen).
    local prepared = {}
    for _, output in pairs(self.outputs) do
        local node = nodeMap[output.nodeUniqueId]
        if node ~= nil and node.hasProduction and not prepared[output.nodeUniqueId] then
            prepared[output.nodeUniqueId] = true
            -- Reihenfolge wichtig: ERST Wasser auffüllen, DANN einschalten.
            -- Der HofBergmann-setProductionState verweigert das Einschalten,
            -- wenn beim Aufruf nicht ALLE Inputs (inkl. Wasser) vorhanden sind.
            self:autoSupplyWater(node)
            node:ensureProductionsActive()
        end
    end

    for _, output in pairs(self.outputs) do
        output.lastMovedLiters = 0
        local node = nodeMap[output.nodeUniqueId]
        if node ~= nil then
            self:processOutput(node, output, nodeMap, feePerLiter)
        end
    end

    self.stats:onTickEnd()
end

function FlowNetwork:processOutput(node, output, nodeMap, feePerLiter)
    local ft = output.fillTypeIndex
    local ftName = g_fillTypeManager:getFillTypeNameByIndex(ft) or "?"

    if output.mode == FlowOutput.MODE_HOLD then
        node:setProductionOutputSell(ft, false)
        return
    end

    if output.mode == FlowOutput.MODE_DISCARD then
        -- Ersatzlos entfernen (für Güter ohne Marktwert, z.B. Schmutzwasser):
        -- kein Geld, keine Verkaufsstelle nötig – einfach entnehmen & verwerfen.
        node:setProductionOutputSell(ft, false)
        local available = node:getOutputLevel(ft)
        if output.ratePerHour ~= nil then
            available = math.min(available, output.ratePerHour)
        end
        if available > 0.0001 then
            local discarded = node:extract(ft, available)
            output.lastMovedLiters = output.lastMovedLiters + discarded
            self.stats:recordDiscarded(ft, node:getUniqueId(), discarded)
            if self.debugTick then
                print(string.format("FLOWLINK_TICK: VERWERFE %s / %s: %.1f L",
                    node:getName(), ftName, discarded))
            end
        end
        return
    end

    if output.mode == FlowOutput.MODE_SELL then
        local rate = output.ratePerHour
        if node.hasProduction then
            -- Storage-Output nativ direktverkaufen (an der Produktion).
            node:setProductionOutputSell(ft, true)
            -- ZUSÄTZLICH die physische Ausgabe (Objektlager + freistehende
            -- Paletten, z.B. Wollballen der Presse) am Markt verkaufen – die
            -- erfasst der native Direktverkauf NICHT.
            local avail = node:getPhysicalLevel(ft)
            if rate ~= nil then avail = math.min(avail, rate) end
            if avail > 0.0001 then
                output.lastMovedLiters = output.lastMovedLiters
                    + self:sellAtMarket(node, ft, ftName, node:extractPhysical(ft, avail))
            end
            return
        end
        -- Nicht-Produktionen (Silo/Stall/Paletten/Objektlager/Misthaufen):
        -- alles bis zur Menge/h entnehmen und zum Marktpreis gutschreiben.
        node:setProductionOutputSell(ft, false)
        local available = node:getOutputLevel(ft)
        if rate ~= nil then available = math.min(available, rate) end
        if available > 0.0001 then
            output.lastMovedLiters = output.lastMovedLiters
                + self:sellAtMarket(node, ft, ftName, node:extract(ft, available))
        end
        return
    end

    -- DISTRIBUTE oder STORE: Güter bewegen.
    node:setProductionOutputSell(ft, false)

    local available = node:getOutputLevel(ft)
    -- Transport-Menge/h begrenzen (Tick ist stündlich).
    if output.ratePerHour ~= nil then
        available = math.min(available, output.ratePerHour)
    end
    if self.debugTick then
        print(string.format("FLOWLINK_TICK: %s / %s mode=%s available=%.1f",
            node:getName(), ftName, output.mode, available))
    end
    if available <= 0.0001 then
        return
    end

    local targets = self:getTargets(node, output, nodeMap)
    if self.debugTick then
        print(string.format("FLOWLINK_TICK:   Ziele=%d Pins=%d split=%s",
            #targets, #output.targetUniqueIds, output.splitMode))
    end
    self:distributeToTargets(node, output, ft, targets, available, feePerLiter)
end

-- Verteilt 'available' Liter auf die Zielliste. Bei EVEN erst gleichmäßig
-- (Menge/#Ziele), danach ein Prioritäts-Durchlauf für den Rest (nichts liegt
-- brach). Bei PRIORITY nur der Prioritäts-Durchlauf (Ziel 1 zuerst füllen).
function FlowNetwork:distributeToTargets(node, output, ft, targets, available, feePerLiter)
    if #targets == 0 or available <= 0.0001 then
        return
    end
    local function give(target, delta)
        if delta <= 0.0001 then return end
        local moved = self:transfer(node, target, ft, delta, feePerLiter)
        if self.debugTick then
            print(string.format("FLOWLINK_TICK:   -> %s bewegt=%.1f", target:getName(), moved))
        end
        self.stats:recordMoved(ft, node:getUniqueId(), moved)
        output.lastMovedLiters = output.lastMovedLiters + moved
        available = available - moved
    end

    if output.splitMode == FlowOutput.SPLIT_EVEN and #targets > 1 then
        local share = available / #targets
        for _, target in ipairs(targets) do
            give(target, math.min(share, target:getInputFreeCapacity(ft), available))
        end
    end
    -- Prioritäts-Durchlauf (füllt der Reihe nach; räumt EVEN-Rest ab).
    for _, target in ipairs(targets) do
        if available <= 0.0001 then break end
        give(target, math.min(available, target:getInputFreeCapacity(ft)))
    end
end

-- Ermittelt die Zielknoten (gepinnt oder nach Nähe sortierte Bedarfsträger).
function FlowNetwork:getTargets(node, output, nodeMap)
    local ft = output.fillTypeIndex
    local farmId = node:getFarmId()
    local sourceId = node:getUniqueId()

    -- Gepinnte Ziele (in Pin-Reihenfolge; nur die mit Bedarf/freiem Platz).
    if output:hasTargets() then
        local result = {}
        for _, id in ipairs(output.targetUniqueIds) do
            local t = nodeMap[id]
            if t ~= nil and t:supportsInput(ft) and t:getInputFreeCapacity(ft) > 0.0001 then
                table.insert(result, t)
            end
        end
        return result
    end

    local candidates = {}
    for _, other in pairs(nodeMap) do
        if other:getUniqueId() ~= sourceId and other:getFarmId() == farmId then
            local accepts
            if output.mode == FlowOutput.MODE_STORE then
                accepts = other.hasSilo and other:supportsInput(ft)
            else
                accepts = other:supportsInput(ft)
            end
            if accepts and other:getInputFreeCapacity(ft) > 0.0001 then
                table.insert(candidates, other)
            end
        end
    end

    local sx, sz = node:getPosition()
    table.sort(candidates, function(a, b)
        local ax, az = a:getPosition()
        local bx, bz = b:getPosition()
        return ((ax - sx) ^ 2 + (az - sz) ^ 2) < ((bx - sx) ^ 2 + (bz - sz) ^ 2)
    end)
    return candidates
end

-- Bewegt bis zu 'delta' Liter von source nach target, bucht Gebühr, gibt die
-- tatsächlich bewegte Menge zurück.
function FlowNetwork:transfer(sourceNode, targetNode, fillTypeIndex, delta, feePerLiter)
    local extracted = sourceNode:extract(fillTypeIndex, delta)
    if extracted <= 0 then
        return 0
    end
    local injected = targetNode:inject(fillTypeIndex, extracted)
    local overflow = extracted - injected
    if overflow > 0.0001 then
        -- Überlauf zurück in die Quelle. Manche Quellen (z.B. freistehende
        -- Paletten) können NICHT zurücknehmen -> sonst gingen Güter verloren.
        local returned = sourceNode:inject(fillTypeIndex, overflow)
        local lost = overflow - returned
        if lost > 0.5 then
            Logging.warning(("FlowLink: %.0f L %s konnten nach %s weder geliefert "
                .. "noch zur Quelle %s zurückgebucht werden (Verlust vermieden? Bitte melden)."):format(
                lost, g_fillTypeManager:getFillTypeNameByIndex(fillTypeIndex) or "?",
                targetNode:getName(), sourceNode:getName()))
        end
    end
    if injected > 0 and feePerLiter > 0 then
        g_currentMission:addMoney(-injected * feePerLiter, sourceNode:getFarmId(),
            MoneyType.TRANSFER, true, true)
        self.stats:recordFee(fillTypeIndex, injected * feePerLiter)
    end

    -- Automatik: gefütterte Produktion zum Laufen bringen. ERST Wasser, DANN
    -- einschalten (setProductionState prüft beim Einschalten alle Inputs).
    if injected > 0 and targetNode.hasProduction then
        self:autoSupplyWater(targetNode)
        targetNode:ensureProductionsActive()
    end

    return injected
end

-- Verkauft 'sold' Liter des Fill-Types zum Marktpreis (Gutschrift + Debug).
-- Gibt die verkaufte Menge zurück (0 falls nichts).
function FlowNetwork:sellAtMarket(node, ft, ftName, sold)
    if sold == nil or sold <= 0 then
        return 0
    end
    local price = 0
    local em = g_currentMission and g_currentMission.economyManager
    if em ~= nil and em.getPricePerLiter ~= nil then
        price = em:getPricePerLiter(ft) or 0
    end
    if price <= 0 then
        local fillType = g_fillTypeManager:getFillTypeByIndex(ft)
        price = (fillType and fillType.pricePerLiter) or 0
    end
    g_currentMission:addMoney(sold * price, node:getFarmId(), MoneyType.SOLD_PRODUCTS, true, true)
    self.stats:recordSold(ft, node:getUniqueId(), sold, sold * price)
    if self.debugTick then
        print(string.format("FLOWLINK_TICK: VERKAUF %s / %s: %.1f L @ %.3f = %.0f",
            node:getName(), ftName, sold, price, sold * price))
    end
    return sold
end

-- Füllt den Wasser-Input einer Produktion auf und bucht Wasser zum Marktpreis
-- (Wasser ist billig; ohne läuft z.B. die Wollwäsche nicht).
function FlowNetwork:autoSupplyWater(node)
    local added = node:supplyWater()
    if added <= 0.0001 then
        return
    end
    local price = 0
    local em = g_currentMission and g_currentMission.economyManager
    if em ~= nil and em.getPricePerLiter ~= nil and FillType ~= nil and FillType.WATER ~= nil then
        price = em:getPricePerLiter(FillType.WATER) or 0
    end
    if price > 0 then
        local moneyType = MoneyType.PURCHASE_WATER or MoneyType.OTHER or MoneyType.TRANSFER
        g_currentMission:addMoney(-added * price, node:getFarmId(), moneyType, true, true)
        self.stats:recordWaterCost(added * price)
    end
end

-- ---------------------------------------------------------------------------
-- Persistenz
-- ---------------------------------------------------------------------------

function FlowNetwork:saveToXMLFile(path)
    local xmlFile = XMLFile.create("FlowLinkXML", path, FlowNetwork.XML_ROOT)
    if xmlFile == nil then
        Logging.warning("FlowLink: Konnte Speicherdatei nicht anlegen: %s", tostring(path))
        return false
    end

    self.settings:saveToXMLFile(xmlFile, FlowNetwork.XML_ROOT .. ".settings")
    self.stats:saveToXMLFile(xmlFile, FlowNetwork.XML_ROOT .. ".stats")

    local i = 0
    for _, output in pairs(self.outputs) do
        if output.mode ~= FlowOutput.MODE_HOLD or output:hasTargets()
            or output.ratePerHour ~= nil then
            local key = string.format("%s.outputs.output(%d)", FlowNetwork.XML_ROOT, i)
            output:saveToXMLFile(xmlFile, key)
            i = i + 1
        end
    end

    local j = 0
    for uniqueId, name in pairs(self.ignoredNodes) do
        local key = string.format("%s.ignored.node(%d)", FlowNetwork.XML_ROOT, j)
        xmlFile:setString(key .. "#uniqueId", uniqueId)
        xmlFile:setString(key .. "#name", name or "?")
        j = j + 1
    end

    xmlFile:save()
    xmlFile:delete()
    return true
end

function FlowNetwork:loadFromXMLFile(path)
    if not fileExists(path) then
        return false
    end
    local xmlFile = XMLFile.load("FlowLinkXML", path)
    if xmlFile == nil then
        return false
    end

    self.settings:loadFromXMLFile(xmlFile, FlowNetwork.XML_ROOT .. ".settings")
    self.stats:loadFromXMLFile(xmlFile, FlowNetwork.XML_ROOT .. ".stats")

    self.outputs = {}
    xmlFile:iterate(FlowNetwork.XML_ROOT .. ".outputs.output", function(_, key)
        local output = FlowOutput.loadFromXMLFile(xmlFile, key)
        if output ~= nil then
            self.outputs[output:getKey()] = output
        end
    end)

    self.ignoredNodes = {}
    xmlFile:iterate(FlowNetwork.XML_ROOT .. ".ignored.node", function(_, key)
        local uniqueId = xmlFile:getString(key .. "#uniqueId")
        if uniqueId ~= nil and uniqueId ~= "" then
            self.ignoredNodes[uniqueId] = xmlFile:getString(key .. "#name") or "?"
        end
    end)

    xmlFile:delete()
    return true
end
