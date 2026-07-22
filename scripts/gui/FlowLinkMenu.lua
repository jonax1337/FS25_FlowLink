--
-- FlowLinkMenu
--
-- Eigenes Vollbild-TabbedMenu (Muster nach Courseplay CpInGameMenu). Enthält
-- aktuell eine Seite: das Netzwerk (Master-Detail). Wird per Hotkey über eine
-- MessageCenter-Nachricht geöffnet.
--

FlowLinkMenu = {}
local FlowLinkMenu_mt = Class(FlowLinkMenu, TabbedMenu)

function FlowLinkMenu.new(target, customMt, messageCenter, l10n, inputManager)
    local self = FlowLinkMenu:superClass().new(target, customMt or FlowLinkMenu_mt,
        messageCenter, l10n, inputManager)
    self.messageCenter = messageCenter
    self.l10n = l10n
    self.inputManager = inputManager

    self.defaultMenuButtonInfo = {}
    self.backButtonInfo = {}

    self.messageCenter:subscribe(MessageType.GUI_FLOWLINK_OPEN, function()
        g_gui:showGui("FlowLinkMenu")
        self:changeScreen(FlowLinkMenu)
        self:updatePages()
    end, self)

    return self
end

-- Statisches Setup: Frame + Container laden. Einmal beim Kartenstart.
function FlowLinkMenu.setupGui(modDirectory)
    if FlowLinkMenu.guiSetup then
        return
    end
    MessageType.GUI_FLOWLINK_OPEN = nextMessageTypeId()

    FlowLinkNetworkFrame.setupGui(modDirectory)
    FlowLinkStatsFrame.setupGui(modDirectory)
    FlowLinkSettingsFrame.setupGui(modDirectory)

    g_flowLinkMenu = FlowLinkMenu.new(nil, nil, g_messageCenter, g_i18n, g_inputBinding)
    g_gui:loadGui(Utils.getFilename("scripts/gui/FlowLinkMenu.xml", modDirectory),
        "FlowLinkMenu", g_flowLinkMenu)

    FlowLinkMenu.guiSetup = true
end

function FlowLinkMenu:onGuiSetupFinished()
    FlowLinkMenu:superClass().onGuiSetupFinished(self)
    self:initializePages()
    self:setupMenuPages()
end

function FlowLinkMenu:getAllPages()
    return { self.pageProduction, self.pageSilo, self.pageHusbandry, self.pageStats, self.pageSettings }
end

function FlowLinkMenu:initializePages()
    self.clickBackCallback = function()
        self:exitMenu()
    end
    -- Fester Gebäudetyp auf die 3 Gebäude-Seiten (überlebt loadGui).
    local buildingPages = { self.pageProduction, self.pageSilo, self.pageHusbandry }
    for i, page in ipairs(buildingPages) do
        if page ~= nil then
            page.fixedType = i
        end
    end
    for _, page in ipairs(self:getAllPages()) do
        if page ~= nil and page.initialize ~= nil then
            page:initialize(self)
        end
    end
end

function FlowLinkMenu:setupMenuPages()
    -- getUVs rechnet relativ zu 1024 -> volle Fläche = {0,0,1024,1024}.
    local uvs = GuiUtils.getUVs({ 0, 0, 1024, 1024 })
    local icons = {
        "gui/flowlink_production.dds", "gui/flowlink_silo.dds",
        "gui/flowlink_animals.dds", "gui/flowlink_stats.dds",
        "gui/flowlink_settings.dds",
    }
    for i, page in ipairs(self:getAllPages()) do
        if page ~= nil then
            local icon = Utils.getFilename(icons[i], FlowLinkMain.modDirectory)
            self:registerPage(page, i, function() return true end)
            self:addPageTab(page, icon, uvs)
        end
    end
end

function FlowLinkMenu:setupMenuButtonInfo()
    FlowLinkMenu:superClass().setupMenuButtonInfo(self)

    local backFn = function() self:exitMenu() end
    self.backButtonInfo = {
        inputAction = InputAction.MENU_BACK,
        text = g_i18n:getText("button_back"),
        callback = backFn,
    }
    self.nextPageButtonInfo = {
        inputAction = InputAction.MENU_PAGE_NEXT,
        text = g_i18n:getText("ui_ingameMenuNext"),
        callback = self:makeSelfCallback(self.onPageNext),
    }
    self.prevPageButtonInfo = {
        inputAction = InputAction.MENU_PAGE_PREV,
        text = g_i18n:getText("ui_ingameMenuPrev"),
        callback = self:makeSelfCallback(self.onPagePrevious),
    }
    self.defaultMenuButtonInfo = { self.backButtonInfo, self.nextPageButtonInfo, self.prevPageButtonInfo }

    self.defaultMenuButtonInfoByActions[InputAction.MENU_BACK] = self.defaultMenuButtonInfo[1]
    self.defaultMenuButtonInfoByActions[InputAction.MENU_PAGE_NEXT] = self.defaultMenuButtonInfo[2]
    self.defaultMenuButtonInfoByActions[InputAction.MENU_PAGE_PREV] = self.defaultMenuButtonInfo[3]

    self.defaultButtonActionCallbacks = {
        [InputAction.MENU_BACK] = backFn,
        [InputAction.MENU_PAGE_NEXT] = self:makeSelfCallback(self.onPageNext),
        [InputAction.MENU_PAGE_PREV] = self:makeSelfCallback(self.onPagePrevious),
    }
end

function FlowLinkMenu:onPageChange(pageIndex, pageMappingIndex, element, skipTabVisualUpdate)
    FlowLinkMenu:superClass().onPageChange(self, pageIndex, pageMappingIndex, element, skipTabVisualUpdate)
    if self.currentPage ~= nil and self.currentPage.refresh ~= nil then
        self.currentPage:refresh()
    end
end

function FlowLinkMenu:onButtonBack()
    self:exitMenu()
end

function FlowLinkMenu:reset()
    FlowLinkMenu:superClass().reset(self)
end
