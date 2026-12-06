local _, ns = ...

-- ---------------------------------------------------------------------------
-- The Equipment Manager window
-- ---------------------------------------------------------------------------
-- The set list in a dialog of its own, for when the Character window isn't
-- open (Docked.lua shows the list on its tab). Opened by the Show Equipment Manager
-- key binding, a /click macro, or Options. Out of combat only: while open it holds
-- the D-pad and face buttons through override bindings, which can't change
-- in combat, so combat closes it.
local CLOSE_WIDTH, CLOSE_HEIGHT = 140, 26
local PADDING, TOP = 24, 44
local WIDTH = PADDING + ns.SET_LIST_WIDTH + PADDING

local TITLE = ns.GameString("EQUIPMENT_MANAGER", "Equipment Manager")
local EMPTY_TEXT = "You have no saved equipment sets.\n\nSave one with New Set in the Character window's"
    .. " Equipment Manager tab."

-- ---------------------------------------------------------------------------
-- The dialog: the Game Menu's border and title plate, like TotemBarForGamepad's
-- guide windows. Escape closes it; it can be dragged.
-- ---------------------------------------------------------------------------
local window = CreateFrame("Frame", "EquipmentManagerForGamepadWindow", UIParent)
ns.window = window
window:SetSize(WIDTH, 300)
window:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
window:SetFrameStrata("DIALOG")
window:SetClampedToScreen(true)
window:SetMovable(true)
window:EnableMouse(true)
window:RegisterForDrag("LeftButton")
window:SetScript("OnDragStart", window.StartMoving)
window:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    -- Otherwise the client restores its own cached spot at the next login.
    self:SetUserPlaced(false)
end)
window:Hide()
if UISpecialFrames then table.insert(UISpecialFrames, "EquipmentManagerForGamepadWindow") end

local base = window:GetFrameLevel()
local header = ns.AddDialogChrome(window, TITLE)

local cornerClose = ns.SafeCreateFrame("Button", nil, window, "UIPanelCloseButton")
cornerClose:SetPoint("TOPRIGHT", window, "TOPRIGHT", -5, -5)
cornerClose:SetFrameLevel(base + 5)
cornerClose:SetScript("OnClick", function() window:Hide() end)

local closeButton = ns.SafeCreateFrame("Button", nil, window, "UIPanelButtonTemplate")
closeButton:SetSize(CLOSE_WIDTH, CLOSE_HEIGHT)
closeButton:SetText(ns.GameString("CLOSE", "Close"))
closeButton:SetScript("OnClick", function() window:Hide() end)

local list
local ShowWindow

list = ns.CreateSetList({
    parent = window,
    navWindow = window,
    titlePlate = header,
    closeButton = closeButton,
    emptyText = EMPTY_TEXT,
    onClose = function() window:Hide() end,
    onEquipped = function()
        if ns.DB().closeAfterEquip then window:Hide() end
    end,
    -- The bind prompt replaces the window while it's up; the window comes
    -- back on the same set.
    onBind = function(set)
        window:Hide()
        local function Resume()
            if not InCombatLockdown() then ShowWindow(list.selected) end
        end
        if not ns.BindSet(set, Resume) then Resume() end
    end,
})
ns.windowList = list
list.scroll:SetPoint("TOPLEFT", window, "TOPLEFT", PADDING, -TOP)

-- Sizes the window to its sets: all of them fit, so it never scrolls.
local function Layout()
    local listHeight = list:Height()
    list.scroll:SetHeight(listHeight)
    closeButton:ClearAllPoints()
    closeButton:SetPoint("TOP", window, "TOP", 0, -(TOP + listHeight + 12))
    window:SetHeight(TOP + listHeight + 12 + CLOSE_HEIGHT + PADDING - 4)
end

function ns.RefreshWindow()
    if not window:IsShown() then return end
    list:Refresh()
    Layout()
    list:UpdateScroll()
end

ShowWindow = function(startItem)
    if InCombatLockdown() then return end
    list:Populate(true)
    Layout()
    list:UpdateScroll()
    list.nav:SetStartItem(list:ItemShown(startItem) and startItem or list:StartItem())
    window:Show()
end

-- Opening from Options closes Options completely first (as Blizzard's own
-- buttons that start another mode do), else both would hold the gamepad.
local waitingForSettings = false
if EventRegistry and EventRegistry.RegisterCallback then
    EventRegistry:RegisterCallback("SettingsPanel.OnHide", function()
        if waitingForSettings then
            waitingForSettings = false
            ShowWindow()
        end
    end, window)
end

function ns.ShowWindow()
    if InCombatLockdown() then
        ns.Message(ns.GameString("ERR_NOT_IN_COMBAT", "You can't do that while in combat."), true)
        return
    end
    if SettingsPanel and SettingsPanel:IsShown() and SettingsPanel.Close then
        waitingForSettings = true
        local skipTransitionBackToOpeningPanel = true
        SettingsPanel:Close(skipTransitionBackToOpeningPanel)
        return
    end
    ShowWindow()
end

-- The Show Equipment Manager binding: inside the Character window it moves the
-- gamepad into the docked list (Docked.lua); elsewhere it opens or closes
-- this window.
function ns.ToggleWindow()
    if ns.DockedToggle and ns.DockedToggle() then return end
    if window:IsShown() then window:Hide() else ns.ShowWindow() end
end

window:HookScript("OnHide", ns.HideTooltip)

-- What key bindings and macros click: Key Bindings > AddOns > "Show Gear
-- Sets", or a macro with /click EquipmentManagerForGamepadToggle on an action bar.
local toggle = CreateFrame("Button", "EquipmentManagerForGamepadToggle", UIParent)
toggle:RegisterForClicks("AnyDown")
toggle:SetScript("OnClick", function() ns.ToggleWindow() end)
