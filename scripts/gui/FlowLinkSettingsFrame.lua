--
-- FlowLinkSettingsFrame
--
-- Die Settings-Seite (eigene Page) mit NATIVEN Widgets: MultiTextOption
-- (< Wert >-Umschalter) für Gebühr und Standard-Menge/h. Muster nach
-- Courseplay GlobalSettingsFrame.
--

FlowLinkSettingsFrame = {}
local FlowLinkSettingsFrame_mt = Class(FlowLinkSettingsFrame, TabbedMenuFrameElement)

FlowLinkSettingsFrame.FEE_PRESETS = { 0, 0.01, 0.02, 0.05, 0.10 }
FlowLinkSettingsFrame.RATE_PRESETS = { false, 100, 250, 500, 1000, 2000, 5000, 10000 }

function FlowLinkSettingsFrame.new(target, mt)
    local self = TabbedMenuFrameElement.new(target, mt or FlowLinkSettingsFrame_mt)
    return self
end

function FlowLinkSettingsFrame.setupGui(modDirectory)
    local frame = FlowLinkSettingsFrame.new()
    g_gui:loadGui(
        Utils.getFilename("scripts/gui/FlowLinkPageSettings.xml", modDirectory),
        "flowLinkPageSettings", frame, true)
    return frame
end

function FlowLinkSettingsFrame:initialize(menu)
    self.menu = menu
end

function FlowLinkSettingsFrame:getSettings()
    return FlowLinkMain ~= nil and FlowLinkMain.network ~= nil and FlowLinkMain.network.settings or nil
end

local function setLabel(option, text)
    if option ~= nil then
        local lbl = option:getDescendantByName("label")
        if lbl ~= nil then
            lbl:setText(text)
        end
    end
end

local function tintRow(row, presetName)
    if row == nil or row.setImageColor == nil then
        return
    end
    if g_gui ~= nil and g_gui.presets ~= nil and g_gui.presets[presetName] ~= nil then
        row:setImageColor(1, unpack(GuiUtils.getColorArray(g_gui.presets[presetName])))
    else
        row:setImageColor(1, 0.1, 0.11, 0.14, 0.6)
    end
end

function FlowLinkSettingsFrame:onGuiSetupFinished()
    FlowLinkSettingsFrame:superClass().onGuiSetupFinished(self)

    -- Dunkle Zeilen-Hintergründe (Zebra), sonst greller weißer Kasten.
    tintRow(self.feeRow, "fs25_colorGreyDark_50")
    tintRow(self.rateRow, "fs25_colorGreyDark")

    if self.feeOption ~= nil then
        setLabel(self.feeOption, g_i18n:getText("flowlink_setting_fee"))
        local texts = {}
        for _, v in ipairs(FlowLinkSettingsFrame.FEE_PRESETS) do
            table.insert(texts, v <= 0 and g_i18n:getText("flowlink_off") or string.format("%.2f", v))
        end
        self.feeOption:setTexts(texts)
    end

    if self.rateOption ~= nil then
        setLabel(self.rateOption, g_i18n:getText("flowlink_setting_rate"))
        local texts = {}
        for _, v in ipairs(FlowLinkSettingsFrame.RATE_PRESETS) do
            table.insert(texts, v == false and g_i18n:getText("flowlink_rateUnlimited") or string.format("%d L/h", v))
        end
        self.rateOption:setTexts(texts)
    end
end

function FlowLinkSettingsFrame:onFrameOpen()
    FlowLinkSettingsFrame:superClass().onFrameOpen(self)
    self:refresh()
end

-- Setzt die Widget-Stände auf die aktuellen Werte (ohne onClick auszulösen).
function FlowLinkSettingsFrame:refresh()
    if self.categoryHeaderText ~= nil then
        self.categoryHeaderText:setText("FlowLink  —  " .. g_i18n:getText("flowlink_settings"))
    end

    -- Nur Zurück-Button (keine Modus/Ziel-Buttons der Gebäude-Seiten).
    local buttons = {}
    if self.menu ~= nil and self.menu.backButtonInfo ~= nil then
        table.insert(buttons, self.menu.backButtonInfo)
    end
    self:setMenuButtonInfo(buttons)
    self:setMenuButtonInfoDirty()

    local s = self:getSettings()
    if s == nil then
        return
    end

    if self.feeOption ~= nil then
        local idx = 1
        for i, v in ipairs(FlowLinkSettingsFrame.FEE_PRESETS) do
            if math.abs((s.feePerLiter or 0) - v) < 0.0001 then idx = i break end
        end
        self.feeOption:setState(idx, false)
    end

    if self.rateOption ~= nil then
        local idx = 1
        for i, v in ipairs(FlowLinkSettingsFrame.RATE_PRESETS) do
            local val = (v == false) and nil or v
            if val == s.defaultRatePerHour then idx = i break end
        end
        self.rateOption:setState(idx, false)
    end
end

-- onClick der MultiTextOption: aktuellen State auslesen und übernehmen.
function FlowLinkSettingsFrame:onFeeChanged()
    local s = self:getSettings()
    if s == nil or self.feeOption == nil then
        return
    end
    local v = FlowLinkSettingsFrame.FEE_PRESETS[self.feeOption:getState()]
    if v ~= nil then
        s.feePerLiter = v
    end
end

function FlowLinkSettingsFrame:onRateChanged()
    local s = self:getSettings()
    if s == nil or self.rateOption == nil then
        return
    end
    local v = FlowLinkSettingsFrame.RATE_PRESETS[self.rateOption:getState()]
    s.defaultRatePerHour = (v == false) and nil or v
end
