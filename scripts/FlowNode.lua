--
-- FlowNode
--
-- Adapter über ein Placeable. Vereinheitlicht den sehr unterschiedlichen
-- Zugriff auf Produktionen, Silos/Lager und Tierställe hinter einer
-- gemeinsamen Schnittstelle:
--
--   node:getOutputs()  -> { {fillTypeIndex=, level=}, ... }   (was rausfließen kann)
--   node:getInputs()   -> { {fillTypeIndex=, freeCapacity=}, ... } (was reinfließen kann)
--   node:extract(ft, liters) -> tatsächlich entnommene Menge
--   node:inject(ft, liters)  -> tatsächlich eingefüllte Menge
--
-- Alle Zugriffe sind defensiv (nil-Checks), damit fremde/unerwartete
-- Placeable-Varianten keinen Lua-Fehler auslösen, sondern einfach ignoriert
-- werden.
--

FlowNode = {}
local FlowNode_mt = { __index = FlowNode }

-- Ermittelt die storage-basierten Stall-Output-Fill-Types (Milch, Gülle, Mist)
-- direkt aus den vorhandenen Output-Specs. Paletten-Outputs (Eier/Wolle/Honig)
-- liegen NICHT im Storage (separate Palettenobjekte) und sind daher nicht als
-- Fill-Level transportierbar – sie werden bewusst ausgelassen.
local function collectHusbandryOutputs(placeable)
    local outputs = {}

    local milk = placeable.spec_husbandryMilk
    if milk ~= nil and milk.fillTypes ~= nil then
        for _, ft in ipairs(milk.fillTypes) do
            outputs[ft] = true
        end
    end

    local liquid = placeable.spec_husbandryLiquidManure
    if liquid ~= nil and liquid.fillType ~= nil then
        outputs[liquid.fillType] = true
    end

    -- Fester Mist wird auf der Straw-Spec als outputFillType (= MANURE) geführt.
    local straw = placeable.spec_husbandryStraw
    if straw ~= nil and straw.outputFillType ~= nil then
        outputs[straw.outputFillType] = true
    end

    return outputs
end

-- Stall-INPUTS im geteilten Storage (Einstreu/Stroh + Wasser). Futter läuft
-- separat über spec_husbandryFood.
local function collectHusbandryInputs(placeable)
    local inputs = {}

    local straw = placeable.spec_husbandryStraw
    if straw ~= nil and straw.inputFillType ~= nil then
        inputs[straw.inputFillType] = true
    end

    local water = placeable.spec_husbandryWater
    if water ~= nil then
        local wft = water.fillType
        if wft == nil and FillType ~= nil then
            wft = FillType.WATER
        end
        if wft ~= nil then
            inputs[wft] = true
        end
    end

    return inputs
end

-- Versucht, ein Placeable in einen FlowNode zu wrappen. Gibt nil zurück, wenn
-- das Placeable keine unterstützte Güter-Funktion besitzt.
function FlowNode.tryCreate(placeable)
    if placeable == nil then
        return nil
    end

    -- Basis-Produktion ODER Mod-Produktionen, die ProductionPoint erweitern
    -- (z.B. FS25_HofBergmann.extendedProductionPoint -> ExtendedProductionPoint,
    --  eine ProductionPoint-Subklasse mit gleichem storage/inputFillTypeIds/…).
    local hasProduction = (placeable.spec_productionPoint ~= nil
            and placeable.spec_productionPoint.productionPoint ~= nil)
        or (placeable.spec_extendedProductionPoint ~= nil
            and placeable.spec_extendedProductionPoint.productionPoint ~= nil)
    -- Factory: eigene Produktions-Spec (viele Modded-Map-"Produktionen"). Hat
    -- ein Storage + placeable.input/outputFillTypeIdsArray, sonst wie Produktion.
    local hasFactory = placeable.spec_factory ~= nil
        and placeable.spec_factory.storage ~= nil
    local hasSilo = placeable.spec_silo ~= nil
        and placeable.spec_silo.storages ~= nil
    local hasHusbandry = placeable.spec_husbandry ~= nil
    local hasHusbandryFood = placeable.spec_husbandryFood ~= nil
    -- Physischer Paletten-Spawner der Ställe (Wolle/Eier/Honig) – eigene Quelle,
    -- KEIN Storage-Füllstand.
    local hasHusbandryPallets = placeable.spec_husbandryPallets ~= nil
        and placeable.spec_husbandryPallets.fillTypes ~= nil
    local hasObjectStorage = placeable.spec_objectStorage ~= nil
    local hasManureHeap = placeable.spec_manureHeap ~= nil
        and placeable.spec_manureHeap.manureHeap ~= nil

    if not (hasProduction or hasFactory or hasSilo or hasHusbandry or hasHusbandryFood
        or hasHusbandryPallets or hasObjectStorage or hasManureHeap) then
        return nil
    end

    local self = setmetatable({}, FlowNode_mt)
    self.placeable = placeable
    self.hasProduction = hasProduction
    self.hasFactory = hasFactory
    self.hasSilo = hasSilo
    self.hasHusbandry = hasHusbandry
    self.hasHusbandryFood = hasHusbandryFood
    self.hasHusbandryPallets = hasHusbandryPallets
    self.hasObjectStorage = hasObjectStorage
    self.hasManureHeap = hasManureHeap
    -- { [fillTypeIndex] = true } der transportierbaren Stall-Outputs / -Inputs.
    self.husbandryOutputs = hasHusbandry and collectHusbandryOutputs(placeable) or {}
    self.husbandryInputs = hasHusbandry and collectHusbandryInputs(placeable) or {}
    return self
end

function FlowNode:getUniqueId()
    local p = self.placeable
    if p.getUniqueId ~= nil then
        local id = p:getUniqueId()
        if id ~= nil then
            return id
        end
    end
    return p.uniqueId
end

function FlowNode:getFarmId()
    if self.placeable.getOwnerFarmId ~= nil then
        return self.placeable:getOwnerFarmId()
    end
    return 1
end

function FlowNode:getName()
    local p = self.placeable
    if p.getName ~= nil then
        local name = p:getName()
        if name ~= nil and name ~= "" then
            return name
        end
    end
    return "Placeable"
end

-- Weltposition (x, z) für Proximity-Berechnung.
function FlowNode:getPosition()
    local p = self.placeable
    local node = p.rootNode
    if node == nil and p.components ~= nil and p.components[1] ~= nil then
        node = p.components[1].node
    end
    if node ~= nil and entityExists ~= nil and entityExists(node) then
        local x, _, z = getWorldTranslation(node)
        return x, z
    end
    return 0, 0
end

-- Setzt den nativen Ausgabe-Modus einer Produktions-Ausgabe (Direktverkauf).
-- Gibt true zurück, wenn es sich um eine Produktion handelt und gesetzt wurde.
function FlowNode:setProductionOutputSell(fillTypeIndex, sell)
    if not self.hasProduction then
        return false
    end
    local pp = self:getProductionPoint()
    if pp == nil or pp.setOutputDistributionMode == nil or ProductionPoint == nil
        or ProductionPoint.OUTPUT_MODE == nil then
        return false
    end
    local modes = ProductionPoint.OUTPUT_MODE
    local keepMode = modes.STORING or modes.KEEP or modes.STORE  -- kein 0-Fallback
    local mode = sell and modes.DIRECT_SELL or keepMode
    if mode == nil then
        return false  -- kein sicherer Modus ermittelbar -> nichts anfassen
    end
    pp:setOutputDistributionMode(fillTypeIndex, mode)
    return true
end

-- Store-Vorschaubild des Placeables (für Listen-Icons). nil NUR wenn die Datei
-- wirklich fehlt (dann zeigt die UI ein Ersatz-Icon statt Ladefehler).
-- Wichtig: viele Store-Icons sind als .png angegeben, auf der Platte liegt aber
-- nur die .dds (Engine lädt sie automatisch) -> fileExists(.png) schlägt fehl,
-- obwohl das Icon gültig ist. Daher zusätzlich die .dds-Variante prüfen.
function FlowNode:getIconFilename()
    local p = self.placeable
    local f = p.storeItem and p.storeItem.imageFilename
    if f == nil then
        return nil
    end
    if fileExists == nil or fileExists(f) then
        return f
    end
    local dds = f:gsub("%.[Pp][Nn][Gg]$", ".dds")
    if dds ~= f and fileExists(dds) then
        return dds
    end
    return nil
end

-- Kompakte Zusammenfassung der Outputs (mit Füllstand) und Inputs für die
-- Anlagen-Übersicht.
function FlowNode:getSummary()
    local outs = {}
    for _, o in ipairs(self:getOutputs()) do
        local title = g_fillTypeManager:getFillTypeTitleByIndex(o.fillTypeIndex) or "?"
        if o.level ~= nil and o.level >= 1 then
            table.insert(outs, string.format("%s %d", title, math.floor(o.level)))
        else
            table.insert(outs, title)
        end
    end
    local ins = {}
    for _, i in ipairs(self:getInputs()) do
        table.insert(ins, g_fillTypeManager:getFillTypeTitleByIndex(i.fillTypeIndex) or "?")
    end

    local parts = {}
    if #outs > 0 then
        table.insert(parts, "OUT: " .. table.concat(outs, ", "))
    end
    if #ins > 0 then
        table.insert(parts, "IN: " .. table.concat(ins, ", "))
    end
    return table.concat(parts, "   ")
end

-- ---------------------------------------------------------------------------
-- Interne Helfer je Gebäudetyp
-- ---------------------------------------------------------------------------

function FlowNode:getProductionPoint()
    local sp = self.placeable.spec_productionPoint
    if sp ~= nil and sp.productionPoint ~= nil then
        return sp.productionPoint
    end
    local ep = self.placeable.spec_extendedProductionPoint
    if ep ~= nil then
        return ep.productionPoint
    end
    return nil
end

-- Storage einer Factory-Spec (nil falls keine Factory).
function FlowNode:getFactoryStorage()
    local spec = self.placeable.spec_factory
    return spec and spec.storage
end

-- Schaltet alle Produktionslinien dieses Produktions-Nodes EIN (damit eine von
-- FlowLink gefütterte Produktion – z.B. Waschmaschine – auch losläuft).
function FlowNode:ensureProductionsActive()
    if not self.hasProduction then
        return
    end
    local pp = self:getProductionPoint()
    if pp == nil or pp.productions == nil or pp.setProductionState == nil then
        return
    end
    for _, prod in ipairs(pp.productions) do
        if prod.id ~= nil and pp.getIsProductionEnabled ~= nil then
            if not pp:getIsProductionEnabled(prod.id) then
                pp:setProductionState(prod.id, true)
            end
        elseif prod.id ~= nil then
            pp:setProductionState(prod.id, true)
        end
    end
end

-- Füllt den WATER-Input dieses Nodes bis zur freien Kapazität auf und gibt die
-- zugefüllte Menge zurück (für Produktionen, die Wasser brauchen, z.B. Waschen).
-- Gebühr bucht der Aufrufer.
function FlowNode:supplyWater()
    if FillType == nil or FillType.WATER == nil then
        return 0
    end
    local ft = FillType.WATER
    if not self:supportsInput(ft) then
        return 0
    end
    local free = self:getInputFreeCapacity(ft)
    if free <= 0.0001 then
        return 0
    end
    return self:inject(ft, free)
end

-- Sammelt {[fillTypeIndex]=true} für Produktions-Inputs bzw. -Outputs.
-- Primär über die autoritativen Laufzeit-Sets des ProductionPoint
-- (pp.inputFillTypeIds / pp.outputFillTypeIds), die die Engine selbst pflegt
-- (z.B. für ProductionChainManager + HUD). Fallback: die Rezept-Definitionen
-- (pp.productions[].inputs/outputs mit .type) — falls die Sets fehlen.
function FlowNode:collectProductionFillTypes(wantOutputs)
    local result = {}
    local pp = self:getProductionPoint()
    if pp == nil then
        return result
    end

    -- 1) Autoritative Sets (Schlüssel = fillTypeIndex).
    local ids = wantOutputs and pp.outputFillTypeIds or pp.inputFillTypeIds
    if type(ids) == "table" then
        for fillTypeIndex in pairs(ids) do
            result[fillTypeIndex] = true
        end
    end

    -- 2) Fallback über die Rezept-Definitionen.
    if next(result) == nil and pp.productions ~= nil then
        for _, production in ipairs(pp.productions) do
            local list = wantOutputs and production.outputs or production.inputs
            if list ~= nil then
                for _, entry in ipairs(list) do
                    if entry.type ~= nil then
                        result[entry.type] = true
                    end
                end
            end
        end
    end

    return result
end

-- ---------------------------------------------------------------------------
-- Object Storage (Ballen-/Palettenlager) — nur als Quelle (entladen)
-- ---------------------------------------------------------------------------

-- Liest Fill-Type + Liter eines abstrakten Lager-Objekts. Die Daten liegen
-- verschachtelt in einer Attribut-Tabelle (Ballen: baleAttributes, Paletten:
-- palletAttributes/fillUnits) — per Laufzeit-Inspektion bestätigt.
local function getStoredObjectFill(obj)
    if obj == nil then
        return nil, nil
    end

    local attrs = obj.baleAttributes or obj.palletAttributes or obj.attributes
    if attrs ~= nil then
        local ft = attrs.fillType or attrs.fillTypeIndex
        local level = attrs.fillLevel
        if ft ~= nil and level ~= nil then
            return ft, level
        end
    end

    -- Paletten speichern ihren Inhalt evtl. in FillUnits.
    if obj.fillUnits ~= nil then
        for _, unit in pairs(obj.fillUnits) do
            if unit.fillType ~= nil and (unit.fillLevel or 0) > 0 then
                return unit.fillType, unit.fillLevel
            end
        end
    end

    -- Direkte Felder / Methoden (Fallback)
    local ft, level
    if type(obj.getFillType) == "function" then ft = obj:getFillType() end
    ft = ft or obj.fillType or obj.fillTypeIndex
    if type(obj.getFillLevel) == "function" then level = obj:getFillLevel() end
    level = level or obj.fillLevel
    return ft, level
end

-- Map fillTypeIndex -> Gesamtliter im Objektlager.
function FlowNode:getObjectStorageLevels()
    local levels = {}
    if not self.hasObjectStorage then
        return levels
    end
    local spec = self.placeable.spec_objectStorage
    local list = spec and spec.storedObjects
    if list == nil then
        return levels
    end
    for _, obj in ipairs(list) do
        local ft, level = getStoredObjectFill(obj)
        if ft ~= nil and level ~= nil and level > 0 then
            levels[ft] = (levels[ft] or 0) + level
        end
    end
    return levels
end

-- Entnimmt bis zu 'liters', indem GANZE Objekte entfernt werden (nur solche,
-- die noch ins Budget passen). Server-seitig, ohne physisches Spawnen.
function FlowNode:extractFromObjectStorage(fillTypeIndex, liters)
    if not self.hasObjectStorage then
        return 0
    end
    local mission = g_currentMission
    if mission == nil or not mission:getIsServer() then
        return 0
    end
    local p = self.placeable
    local spec = p.spec_objectStorage
    if spec == nil or spec.storedObjects == nil then
        return 0
    end

    local removed = 0
    local changed = false
    local i = 1
    while i <= #spec.storedObjects do
        local obj = spec.storedObjects[i]
        local ft, level = getStoredObjectFill(obj)
        if ft == fillTypeIndex and level ~= nil and level > 0
            and (removed + level) <= liters + 0.001 then
            table.remove(spec.storedObjects, i)
            spec.numStoredObjects = #spec.storedObjects
            if type(obj.delete) == "function" then obj:delete() end
            removed = removed + level
            changed = true
        else
            i = i + 1
        end
    end

    if changed and type(p.setObjectStorageObjectInfosDirty) == "function" then
        p:setObjectStorageObjectInfosDirty()
    end
    return removed
end

-- ---------------------------------------------------------------------------
-- Husbandry-Paletten (Wolle/Eier/Honig) — nur als Quelle (physische Paletten)
-- ---------------------------------------------------------------------------

-- Radius (m) um das Gebäude, in dem freistehende Paletten als "zu diesem
-- Gebäude gehörend" eingesammelt werden. Wolle/Eier landen als PHYSISCHE
-- Paletten, die frei im Stall herumstehen und NICHT mehr vom Spawner getrackt
-- werden — deshalb scannen wir die Welt nach Paletten des Fill-Types statt
-- spec.pallets/fillLevels (die nur die aktuell am Spawner stehenden zählen).
FlowNode.PALLET_PICKUP_RADIUS = 45

-- Ruft fn(pallet, fillUnitIndex) für jede eigene, freistehende Palette des
-- Fill-Types im Umkreis des Gebäudes auf.
function FlowNode:forEachNearbyPallet(fillTypeIndex, fn)
    local mission = g_currentMission
    local vs = mission and mission.vehicleSystem
    local list = vs and vs.vehicles
    if list == nil then
        return
    end
    local bx, bz = self:getPosition()
    local farmId = self:getFarmId()
    local r2 = FlowNode.PALLET_PICKUP_RADIUS * FlowNode.PALLET_PICKUP_RADIUS

    for _, v in ipairs(list) do
        local ps = v ~= nil and v.spec_pallet
        local fu = ps and ps.fillUnitIndex
        if fu ~= nil and v.getFillUnitFillType ~= nil
            and v:getFillUnitFillType(fu) == fillTypeIndex then
            -- nur eigene / unbesitzte Paletten (0 = unbesitzt)
            local owner = v.getOwnerFarmId and v:getOwnerFarmId() or nil
            if owner == nil or owner == 0 or owner == farmId then
                local node = v.rootNode
                if node ~= nil and entityExists ~= nil and entityExists(node) then
                    local x, _, z = getWorldTranslation(node)
                    local dx, dz = x - bx, z - bz
                    if (dx * dx + dz * dz) <= r2 then
                        fn(v, fu)
                    end
                end
            end
        end
    end
end

-- Nodes, bei denen Güter als freistehende Paletten in Gebäudenähe landen:
-- Ställe (Wolle/Eier) UND Produktionen mit Paletten-Ausgabe (z.B. Wollballen-
-- presse -> SHEEPWOOL_CLEANED als woolBundle-Paletten, die rumstehen).
function FlowNode:usesNearbyPallets()
    return self.hasHusbandryPallets or self.hasProduction
end

-- Gesamtliter eines Paletten-Fill-Types in freistehenden Paletten am Gebäude.
function FlowNode:getNearbyPalletLevel(fillTypeIndex)
    if not self:usesNearbyPallets() then
        return 0
    end
    local total = 0
    self:forEachNearbyPallet(fillTypeIndex, function(v, fu)
        total = total + (v:getFillUnitFillLevel(fu) or 0)
    end)
    return total
end

-- Entnimmt bis zu 'liters' aus den freistehenden Paletten am Gebäude. Paletten
-- unterstützen partielle Füllstände: exakt abziehen, geleerte Paletten löschen.
function FlowNode:extractFromNearbyPallets(fillTypeIndex, liters)
    if not self:usesNearbyPallets() then
        return 0
    end
    local mission = g_currentMission
    if mission == nil or not mission:getIsServer() then
        return 0
    end
    local farmId = self:getFarmId()
    local removed = 0
    local emptied = {}

    self:forEachNearbyPallet(fillTypeIndex, function(v, fu)
        if removed >= liters - 0.001 then
            return
        end
        local avail = v:getFillUnitFillLevel(fu) or 0
        local take = math.min(liters - removed, avail)
        if take > 0 and v.addFillUnitFillLevel ~= nil then
            local delta = v:addFillUnitFillLevel(farmId, fu, -take, fillTypeIndex, ToolType.UNDEFINED)
            removed = removed + math.abs(delta or 0)
            if (v:getFillUnitFillLevel(fu) or 0) <= 0.001 then
                table.insert(emptied, v)
            end
        end
    end)

    -- Geleerte Paletten aus der Welt entfernen.
    for _, v in ipairs(emptied) do
        if type(v.delete) == "function" then v:delete() end
    end
    return removed
end

-- PHYSISCHE Ausgabe-Quellen, die der native Produktions-Direktverkauf NICHT
-- erreicht: freistehende Paletten + Objektlager (z.B. Wollballen der Presse
-- landen im spec_objectStorage, nicht im Produktions-Storage).
function FlowNode:getPhysicalLevel(fillTypeIndex)
    local level = self:getNearbyPalletLevel(fillTypeIndex)
    if self.hasObjectStorage then
        level = level + (self:getObjectStorageLevels()[fillTypeIndex] or 0)
    end
    return level
end

function FlowNode:extractPhysical(fillTypeIndex, liters)
    local removed = self:extractFromNearbyPallets(fillTypeIndex, liters)
    if self.hasObjectStorage and (liters - removed) > 0.0001 then
        removed = removed + self:extractFromObjectStorage(fillTypeIndex, liters - removed)
    end
    return removed
end

-- ---------------------------------------------------------------------------
-- Outputs (was aus diesem Node rausfließen kann)
-- ---------------------------------------------------------------------------

function FlowNode:getOutputLevel(fillTypeIndex)
    local level = 0

    if self.hasProduction then
        local pp = self:getProductionPoint()
        if pp ~= nil and pp.storage ~= nil then
            level = level + pp.storage:getFillLevel(fillTypeIndex)
        end
    end

    if self.hasFactory then
        local st = self:getFactoryStorage()
        if st ~= nil then level = level + st:getFillLevel(fillTypeIndex) end
    end

    if self.hasSilo then
        for _, storage in ipairs(self.placeable.spec_silo.storages) do
            level = level + storage:getFillLevel(fillTypeIndex)
        end
    end

    if self.hasHusbandry and self.husbandryOutputs[fillTypeIndex] then
        local p = self.placeable
        if p.getHusbandryFillLevel ~= nil then
            level = level + (p:getHusbandryFillLevel(fillTypeIndex) or 0)
        end
    end

    if self:usesNearbyPallets() then
        level = level + self:getNearbyPalletLevel(fillTypeIndex)
    end

    if self.hasObjectStorage then
        level = level + (self:getObjectStorageLevels()[fillTypeIndex] or 0)
    end

    if self.hasManureHeap then
        level = level + self.placeable.spec_manureHeap.manureHeap:getFillLevel(fillTypeIndex)
    end

    return level
end

function FlowNode:getOutputs()
    local seen = {}
    local outputs = {}

    local function add(fillTypeIndex)
        if fillTypeIndex ~= nil and not seen[fillTypeIndex] then
            local level = self:getOutputLevel(fillTypeIndex)
            seen[fillTypeIndex] = true
            table.insert(outputs, { fillTypeIndex = fillTypeIndex, level = level })
        end
    end

    if self.hasProduction then
        for fillTypeIndex in pairs(self:collectProductionFillTypes(true)) do
            add(fillTypeIndex)
        end
    end
    if self.hasFactory then
        for _, fillTypeIndex in ipairs(self.placeable.outputFillTypeIdsArray or {}) do
            add(fillTypeIndex)
        end
    end
    if self.hasSilo then
        for _, storage in ipairs(self.placeable.spec_silo.storages) do
            for fillTypeIndex in pairs(storage:getSupportedFillTypes()) do
                add(fillTypeIndex)
            end
        end
    end
    if self.hasHusbandry then
        for fillTypeIndex in pairs(self.husbandryOutputs) do
            add(fillTypeIndex)
        end
    end
    if self.hasHusbandryPallets then
        for _, fillTypeIndex in ipairs(self.placeable.spec_husbandryPallets.fillTypes) do
            add(fillTypeIndex)
        end
    end
    if self.hasObjectStorage then
        for fillTypeIndex in pairs(self:getObjectStorageLevels()) do
            add(fillTypeIndex)
        end
    end
    if self.hasManureHeap then
        for fillTypeIndex in pairs(self.placeable.spec_manureHeap.manureHeap:getSupportedFillTypes()) do
            add(fillTypeIndex)
        end
    end

    return outputs
end

-- ---------------------------------------------------------------------------
-- Inputs (was in diesen Node reinfließen kann)
-- ---------------------------------------------------------------------------

function FlowNode:getInputFreeCapacity(fillTypeIndex)
    local free = 0

    if self.hasProduction then
        local pp = self:getProductionPoint()
        if pp ~= nil and pp.storage ~= nil then
            free = free + pp.storage:getFreeCapacity(fillTypeIndex)
        end
    end

    if self.hasFactory then
        local st = self:getFactoryStorage()
        if st ~= nil then free = free + st:getFreeCapacity(fillTypeIndex) end
    end

    if self.hasSilo then
        for _, storage in ipairs(self.placeable.spec_silo.storages) do
            free = free + storage:getFreeCapacity(fillTypeIndex)
        end
    end

    if self.hasHusbandryFood then
        local p = self.placeable
        if p.getFreeFoodCapacity ~= nil then
            free = free + (p:getFreeFoodCapacity(fillTypeIndex) or 0)
        end
    end

    if self.hasHusbandry and self.husbandryInputs[fillTypeIndex] then
        local p = self.placeable
        if p.getHusbandryFreeCapacity ~= nil then
            free = free + (p:getHusbandryFreeCapacity(fillTypeIndex) or 0)
        end
    end

    if self.hasManureHeap then
        free = free + self.placeable.spec_manureHeap.manureHeap:getFreeCapacity(fillTypeIndex)
    end

    return free
end

function FlowNode:getInputs()
    local seen = {}
    local inputs = {}

    local function add(fillTypeIndex)
        if fillTypeIndex ~= nil and not seen[fillTypeIndex] then
            seen[fillTypeIndex] = true
            table.insert(inputs, {
                fillTypeIndex = fillTypeIndex,
                freeCapacity = self:getInputFreeCapacity(fillTypeIndex),
            })
        end
    end

    if self.hasProduction then
        for fillTypeIndex in pairs(self:collectProductionFillTypes(false)) do
            add(fillTypeIndex)
        end
    end
    if self.hasFactory then
        for _, fillTypeIndex in ipairs(self.placeable.inputFillTypeIdsArray or {}) do
            add(fillTypeIndex)
        end
    end
    if self.hasSilo then
        for _, storage in ipairs(self.placeable.spec_silo.storages) do
            for fillTypeIndex in pairs(storage:getSupportedFillTypes()) do
                add(fillTypeIndex)
            end
        end
    end
    if self.hasHusbandryFood then
        local spec = self.placeable.spec_husbandryFood
        if spec.supportedFillTypes ~= nil then
            for fillTypeIndex in pairs(spec.supportedFillTypes) do
                add(fillTypeIndex)
            end
        elseif spec.fillTypes ~= nil then
            for _, fillTypeIndex in ipairs(spec.fillTypes) do
                add(fillTypeIndex)
            end
        end
    end
    if self.hasHusbandry then
        for fillTypeIndex in pairs(self.husbandryInputs) do
            add(fillTypeIndex)
        end
    end
    if self.hasManureHeap then
        for fillTypeIndex in pairs(self.placeable.spec_manureHeap.manureHeap:getSupportedFillTypes()) do
            add(fillTypeIndex)
        end
    end

    return inputs
end

-- Prüft, ob dieser Node den Fill-Type als Input aufnehmen kann.
function FlowNode:supportsInput(fillTypeIndex)
    for _, entry in ipairs(self:getInputs()) do
        if entry.fillTypeIndex == fillTypeIndex then
            return true
        end
    end
    return false
end

-- Prüft, ob dieser Node den Fill-Type als Output liefern kann.
function FlowNode:supportsOutput(fillTypeIndex)
    for _, entry in ipairs(self:getOutputs()) do
        if entry.fillTypeIndex == fillTypeIndex then
            return true
        end
    end
    return false
end

-- ---------------------------------------------------------------------------
-- Güter bewegen
-- ---------------------------------------------------------------------------

-- Entnimmt bis zu 'liters' des Fill-Types. Gibt die tatsächlich entnommene
-- Menge zurück.
function FlowNode:extract(fillTypeIndex, liters)
    if liters <= 0 then
        return 0
    end
    local remaining = liters
    local removed = 0

    if self.hasProduction then
        local pp = self:getProductionPoint()
        if pp ~= nil and pp.storage ~= nil then
            local avail = pp.storage:getFillLevel(fillTypeIndex)
            local take = math.min(remaining, avail)
            if take > 0 then
                pp.storage:setFillLevel(avail - take, fillTypeIndex)
                removed = removed + take
                remaining = remaining - take
            end
        end
    end

    if remaining > 0 and self.hasFactory then
        local st = self:getFactoryStorage()
        if st ~= nil then
            local avail = st:getFillLevel(fillTypeIndex)
            local take = math.min(remaining, avail)
            if take > 0 then
                st:setFillLevel(avail - take, fillTypeIndex)
                removed = removed + take
                remaining = remaining - take
            end
        end
    end

    if remaining > 0 and self.hasSilo then
        for _, storage in ipairs(self.placeable.spec_silo.storages) do
            local avail = storage:getFillLevel(fillTypeIndex)
            local take = math.min(remaining, avail)
            if take > 0 then
                storage:setFillLevel(avail - take, fillTypeIndex)
                removed = removed + take
                remaining = remaining - take
            end
            if remaining <= 0.0001 then break end
        end
    end

    if remaining > 0 and self.hasHusbandry and self.husbandryOutputs[fillTypeIndex] then
        local p = self.placeable
        if p.removeHusbandryFillLevel ~= nil then
            local before = p:getHusbandryFillLevel(fillTypeIndex) or 0
            local take = math.min(remaining, before)
            if take > 0 then
                p:removeHusbandryFillLevel(self:getFarmId(), take, fillTypeIndex)
                -- tatsächlich entnommen anhand der Differenz bestimmen
                local after = p:getHusbandryFillLevel(fillTypeIndex) or 0
                local moved = before - after
                removed = removed + moved
                remaining = remaining - moved
            end
        end
    end

    if remaining > 0 and self:usesNearbyPallets() then
        local moved = self:extractFromNearbyPallets(fillTypeIndex, remaining)
        removed = removed + moved
        remaining = remaining - moved
    end

    if remaining > 0 and self.hasObjectStorage then
        local moved = self:extractFromObjectStorage(fillTypeIndex, remaining)
        removed = removed + moved
        remaining = remaining - moved
    end

    if remaining > 0 and self.hasManureHeap then
        local heap = self.placeable.spec_manureHeap.manureHeap
        local avail = heap:getFillLevel(fillTypeIndex)
        local take = math.min(remaining, avail)
        if take > 0 then
            heap:setFillLevel(avail - take, fillTypeIndex)
            removed = removed + take
            remaining = remaining - take
        end
    end

    return removed
end

-- Füllt bis zu 'liters' des Fill-Types ein. Gibt die tatsächlich eingefüllte
-- Menge zurück.
function FlowNode:inject(fillTypeIndex, liters)
    if liters <= 0 then
        return 0
    end
    local remaining = liters
    local added = 0

    if self.hasProduction then
        local pp = self:getProductionPoint()
        if pp ~= nil and pp.storage ~= nil then
            local free = pp.storage:getFreeCapacity(fillTypeIndex)
            local put = math.min(remaining, free)
            if put > 0 then
                local level = pp.storage:getFillLevel(fillTypeIndex)
                pp.storage:setFillLevel(level + put, fillTypeIndex)
                added = added + put
                remaining = remaining - put
            end
        end
    end

    if remaining > 0 and self.hasFactory then
        local st = self:getFactoryStorage()
        if st ~= nil then
            local free = st:getFreeCapacity(fillTypeIndex)
            local put = math.min(remaining, free)
            if put > 0 then
                st:setFillLevel(st:getFillLevel(fillTypeIndex) + put, fillTypeIndex)
                added = added + put
                remaining = remaining - put
            end
        end
    end

    if remaining > 0 and self.hasSilo then
        for _, storage in ipairs(self.placeable.spec_silo.storages) do
            local free = storage:getFreeCapacity(fillTypeIndex)
            local put = math.min(remaining, free)
            if put > 0 then
                local level = storage:getFillLevel(fillTypeIndex)
                storage:setFillLevel(level + put, fillTypeIndex)
                added = added + put
                remaining = remaining - put
            end
            if remaining <= 0.0001 then break end
        end
    end

    if remaining > 0 and self.hasHusbandryFood then
        local p = self.placeable
        if p.addFood ~= nil then
            local moved = p:addFood(self:getFarmId(), remaining, fillTypeIndex, nil, nil, nil) or 0
            added = added + moved
            remaining = remaining - moved
        end
    end

    -- Stall-Inputs im geteilten Storage (Einstreu/Stroh, Wasser).
    if remaining > 0 and self.hasHusbandry and self.husbandryInputs[fillTypeIndex] then
        local p = self.placeable
        if p.addHusbandryFillLevelFromTool ~= nil then
            local before = p:getHusbandryFillLevel(fillTypeIndex) or 0
            p:addHusbandryFillLevelFromTool(self:getFarmId(), remaining, fillTypeIndex, nil, nil, nil)
            local after = p:getHusbandryFillLevel(fillTypeIndex) or 0
            local moved = after - before
            added = added + moved
            remaining = remaining - moved
        end
    end

    if remaining > 0 and self.hasManureHeap then
        local heap = self.placeable.spec_manureHeap.manureHeap
        local free = heap:getFreeCapacity(fillTypeIndex)
        local put = math.min(remaining, free)
        if put > 0 then
            heap:setFillLevel(heap:getFillLevel(fillTypeIndex) + put, fillTypeIndex)
            added = added + put
            remaining = remaining - put
        end
    end

    -- Sicherheitsnetz: Überlauf zurück in einen Stall-Output (z.B. Milch) buchen.
    if remaining > 0 and self.hasHusbandry and self.husbandryOutputs[fillTypeIndex] then
        local p = self.placeable
        if p.addHusbandryFillLevelFromTool ~= nil then
            local before = p:getHusbandryFillLevel(fillTypeIndex) or 0
            p:addHusbandryFillLevelFromTool(self:getFarmId(), remaining, fillTypeIndex, nil, nil, nil)
            local after = p:getHusbandryFillLevel(fillTypeIndex) or 0
            local moved = after - before
            added = added + moved
            remaining = remaining - moved
        end
    end

    return added
end
