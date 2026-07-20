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
    self.outputs = {}   -- key (nodeId|fillType) -> FlowOutput
    return self
end

-- ---------------------------------------------------------------------------
-- Node-Zugriff
-- ---------------------------------------------------------------------------

function FlowNetwork:buildNodeMap()
    local map = {}
    local mission = g_currentMission
    if mission == nil or mission.placeableSystem == nil then
        return map
    end
    for _, placeable in ipairs(mission.placeableSystem.placeables) do
        local node = FlowNode.tryCreate(placeable)
        if node ~= nil then
            local id = node:getUniqueId()
            if id ~= nil then
                map[id] = node
            end
        end
    end
    return map
end

function FlowNetwork:getAllNodes(farmId)
    local nodes = {}
    for _, node in pairs(self:buildNodeMap()) do
        if farmId == nil or node:getFarmId() == farmId then
            table.insert(nodes, node)
        end
    end
    return nodes
end

function FlowNetwork:getSortedNodes(farmId)
    local nodes = self:getAllNodes(farmId)
    table.sort(nodes, function(a, b)
        return tostring(a:getUniqueId()) < tostring(b:getUniqueId())
    end)
    return nodes
end

function FlowNetwork:getNodeByUniqueId(uniqueId)
    return self:buildNodeMap()[uniqueId]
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
        o.targetUniqueId = nil
    end
    return o
end

function FlowNetwork:setTarget(nodeUniqueId, fillTypeIndex, targetUniqueId)
    local o = self:getOrCreateOutputConfig(nodeUniqueId, fillTypeIndex)
    o.targetUniqueId = targetUniqueId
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

    for _, output in pairs(self.outputs) do
        output.lastMovedLiters = 0
        local node = nodeMap[output.nodeUniqueId]
        if node ~= nil then
            self:processOutput(node, output, nodeMap, feePerLiter)
        end
    end
end

function FlowNetwork:processOutput(node, output, nodeMap, feePerLiter)
    local ft = output.fillTypeIndex

    if output.mode == FlowOutput.MODE_HOLD then
        node:setProductionOutputSell(ft, false)
        return
    end

    if output.mode == FlowOutput.MODE_SELL then
        -- Produktionen verkaufen nativ; für andere Typen (noch) nicht.
        node:setProductionOutputSell(ft, true)
        return
    end

    -- DISTRIBUTE oder STORE: Güter bewegen.
    node:setProductionOutputSell(ft, false)

    local ftName = g_fillTypeManager:getFillTypeNameByIndex(ft) or "?"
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
        print(string.format("FLOWLINK_TICK:   Ziele gefunden: %d (Pin=%s)",
            #targets, tostring(output.targetUniqueId)))
    end

    for _, target in ipairs(targets) do
        if available <= 0.0001 then
            break
        end
        local free = target:getInputFreeCapacity(ft)
        local delta = math.min(available, free)
        if self.debugTick then
            print(string.format("FLOWLINK_TICK:   -> %s free=%.1f delta=%.1f",
                target:getName(), free, delta))
        end
        if delta > 0.0001 then
            local moved = self:transfer(node, target, ft, delta, feePerLiter)
            if self.debugTick then
                print(string.format("FLOWLINK_TICK:      bewegt=%.1f", moved))
            end
            output.lastMovedLiters = output.lastMovedLiters + moved
            available = available - moved
        end
    end
end

-- Ermittelt die Zielknoten (gepinnt oder nach Nähe sortierte Bedarfsträger).
function FlowNetwork:getTargets(node, output, nodeMap)
    local ft = output.fillTypeIndex
    local farmId = node:getFarmId()
    local sourceId = node:getUniqueId()

    if output.targetUniqueId ~= nil then
        local t = nodeMap[output.targetUniqueId]
        if t ~= nil and t:supportsInput(ft) then
            return { t }
        end
        return {}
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
        sourceNode:inject(fillTypeIndex, overflow)
    end
    if injected > 0 and feePerLiter > 0 then
        g_currentMission:addMoney(-injected * feePerLiter, sourceNode:getFarmId(),
            MoneyType.TRANSFER, true, true)
    end
    return injected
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

    local i = 0
    for _, output in pairs(self.outputs) do
        if output.mode ~= FlowOutput.MODE_HOLD or output.targetUniqueId ~= nil
            or output.ratePerHour ~= nil then
            local key = string.format("%s.outputs.output(%d)", FlowNetwork.XML_ROOT, i)
            output:saveToXMLFile(xmlFile, key)
            i = i + 1
        end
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

    self.outputs = {}
    xmlFile:iterate(FlowNetwork.XML_ROOT .. ".outputs.output", function(_, key)
        local output = FlowOutput.loadFromXMLFile(xmlFile, key)
        if output ~= nil then
            self.outputs[output:getKey()] = output
        end
    end)

    xmlFile:delete()
    return true
end
