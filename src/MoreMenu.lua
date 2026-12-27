local _, ns = ...

-- ---------------------------------------------------------------------------
-- The "More" menu on a set: change its name and icon, or delete it
-- ---------------------------------------------------------------------------
-- View on a set opens it, as Blizzard's gamepad screens open a menu for the
-- actions that don't have a button of their own.
--
-- What is Blizzard's and what is ours:
--   - The menu is ours, with the art and measurements of Blizzard's context
--     menu (MenuStyle1Mixin, Blizzard_Menu/Mainline/MenuTemplates.lua).
--     Opening a real one (MenuUtil.CreateContextMenu) from addon code taints
--     the gamepad layer: its MenuProxy suspends the window underneath in the
--     addon's name.
--   - Delete shows Blizzard's own dialog. Its list is empty on screen, but
--     its set buttons should still be there, and each has a delete button
--     whose OnClick shows CONFIRM_DELETE_EQUIPMENT_SET (Camelot/
--     PaperDollFrame.xml; Blizzard's own gamepad menu clicks it while it's
--     hidden). Our menu row is a secure button that clicks it, so the game
--     runs it all untainted. That list only builds buttons for the sets that
--     fit its height (about 7 of 10); for the others, a dialog of our own
--     with the same art asks instead.
--   - Changing the name and icon uses Blizzard's New Set window, which is
--     the same window as its Edit one. Edit can only be opened from
--     Blizzard's menu, so our row clicks New Set, securely, and Popup.lua
--     makes it edit the set.
--
-- The rows are secure buttons, which makes the menu protected: it belongs
-- to UIParent, never to our panel, is placed in screen coordinates, and
-- closes as combat starts, before the lockdown.
local Kit = ns.GamepadKit
local MORE_KEY = "PADBACK"
ns.MORE_KEY = MORE_KEY
local DELETE_DIALOG = "CONFIRM_DELETE_EQUIPMENT_SET"
local SAVE_DIALOG = "CONFIRM_SAVE_EQUIPMENT_SET"
-- MenuStyle1Mixin: the insets, the 20 extra width, 20 high rows.
local INSET_LEFT, INSET_TOP, INSET_RIGHT, INSET_BOTTOM = 8, 8, 8, 15
local WIDTH_PADDING, ROW_HEIGHT = 20, 20

local RENAME_LABEL = ns.GameString("ACTION_LABEL_CHANGE_NAME_AND_ICON_FOR_SET", "Change Name/Icon")
local DELETE_LABEL = ns.GameString("ACTION_LABEL_DELETE_SET", "Delete Set")

-- set: the one the menu is for. onClosed(resume): set by Open; resume is
-- false when combat closed it (the gamepad must not be taken back then).
local set, onClosed

local menu = CreateFrame("Frame", "EquipmentManagerForGamepadMoreMenu", UIParent)
menu:SetFrameStrata("FULLSCREEN_DIALOG")
menu:SetClampedToScreen(true)
menu:EnableMouse(true)
menu:Hide()
local background = menu:CreateTexture(nil, "BACKGROUND")
background:SetPoint("TOPLEFT", -10, 3)
background:SetPoint("BOTTOMRIGHT", 10, -3)
if Kit.AtlasExists("common-dropdown-bg") then
    background:SetAtlas("common-dropdown-bg")
    background:SetAlpha(0.925)
else
    background:SetColorTexture(0.03, 0.03, 0.03, 0.96)
end
local glow = ns.CreateMenuGlow(menu, nil, background)

local function CloseMenu(resume)
    if not menu:IsShown() or InCombatLockdown() then return end
    menu:Hide()
    ns.Play("IG_MAINMENU_OPTION_CHECKBOX_OFF")
    if onClosed then onClosed(resume) end
end

local nav = Kit.CreateFocusNavigator(menu, {
    -- Reached from here only when combat starts; B is handled below.
    onClose = function() CloseMenu(false) end,
    bindingsOnly = true,
    extraKeys = { MORE_KEY },
})
-- The menu glow replaces GamepadKit's, which is the Game Menu's.
if nav.glow then nav.glow:SetAlpha(0) end

local rows = {}
local handle, update = nav.HandleButton, nav.Update
nav.HandleButton = function(navigator, key, down)
    if key == "PAD2" or key == MORE_KEY then
        -- View's release (after the press that opened the menu) does nothing.
        if down ~= false then CloseMenu(true) end
        return true
    end
    return handle(navigator, key)
end
nav.Update = function(navigator)
    update(navigator)
    for i, row in ipairs(rows) do
        row.highlight:SetShown(row.hovered or (navigator.active and navigator.index == i) or false)
    end
end

-- One menu row, the look of MenuTemplates' plain button (MenuVariants.
-- CreateHighlight and CreateFontString). It acts on the release, for the
-- gamepad and the mouse alike, so one press is one click.
local function CreateRow(name, label)
    local row = CreateFrame("Button", name, menu, "SecureActionButtonTemplate")
    row:SetHeight(ROW_HEIGHT)
    row:SetPoint("TOPLEFT", INSET_LEFT, -(INSET_TOP + #rows * ROW_HEIGHT))
    row:SetPoint("RIGHT", -INSET_RIGHT, 0)
    row:RegisterForClicks("AnyUp")
    row:SetAttribute("type", "click")
    row:SetAttribute("useOnKeyDown", false)
    row.highlight = row:CreateTexture(nil, "BACKGROUND")
    row.highlight:SetAllPoints()
    row.highlight:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    row.highlight:SetBlendMode("ADD")
    row.highlight:Hide()
    row.text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.text:SetPoint("LEFT")
    row.text:SetText(label)
    row:SetScript("OnEnter", function() row.hovered = true nav:Update() end)
    row:SetScript("OnLeave", function() row.hovered = false nav:Update() end)
    rows[#rows + 1] = row
    nav:AddItem({ kind = "button", anchor = row, offset = 2, secureButton = name, label = "Select", noScroll = true })
    return row
end
local rename = CreateRow("EquipmentManagerForGamepadMoreRename", RENAME_LABEL)
local delete = CreateRow("EquipmentManagerForGamepadMoreDelete", DELETE_LABEL)

local function Pane()
    local paperDoll = rawget(_G, "PaperDollFrame")
    return paperDoll and paperDoll.EquipmentManagerPane
end

-- ---------------------------------------------------------------------------
-- Change name and icon
-- ---------------------------------------------------------------------------
rename:SetScript("PreClick", function(self)
    if InCombatLockdown() then return end
    local pane = Pane()
    self:SetAttribute("clickbutton", pane and pane.NewSet or nil)
    ns.EditSetInPopup(set)
end)
rename:SetScript("PostClick", function()
    CloseMenu(true)
end)

-- ---------------------------------------------------------------------------
-- Delete
-- ---------------------------------------------------------------------------
-- Blizzard's own list button for a set (unseen: that list is empty on
-- screen), or nil when it has none.
function ns.BlizzardSetButton(setID)
    local pane = Pane()
    local scrollBox = pane and pane.ScrollBox
    if not (scrollBox and scrollBox.GetFrames) then return nil end
    local ok, frames = pcall(scrollBox.GetFrames, scrollBox)
    if not ok or type(frames) ~= "table" then return nil end
    for _, frame in ipairs(frames) do
        if ns.Readable(frame.setID) == setID then return frame end
    end
end

-- Whether Blizzard's save or delete question is on screen.
function ns.GameDialogShown()
    local visible = rawget(_G, "StaticPopup_Visible")
    if not visible then return false end
    for _, which in ipairs({ DELETE_DIALOG, SAVE_DIALOG }) do
        local ok, name = pcall(visible, which)
        if ok and name then return true end
    end
    return false
end

-- Our own dialog, for saving or deleting a set Blizzard's list has no button
-- for. The parts of
-- StaticPopupTemplate (Blizzard_StaticPopup_Game/GameDialog.xml and .lua):
-- 320 wide, 135 below the top of the screen, the text 290 wide and 16 from
-- the top, two 120x21 buttons 10 apart and 9 under it, 16 below those.
local confirm = CreateFrame("Frame", "EquipmentManagerForGamepadConfirm", UIParent)
confirm:SetFrameStrata("DIALOG")
confirm:SetPoint("TOP", UIParent, "TOP", 0, -135)
confirm:EnableMouse(true)
confirm:Hide()
local dark = confirm:CreateTexture(nil, "BACKGROUND", nil, -7)
dark:SetPoint("TOPLEFT", 7, -7)
dark:SetPoint("BOTTOMRIGHT", -7, 7)
if Kit.AtlasExists("UI-DialogBox-Background-Dark") then
    dark:SetAtlas("UI-DialogBox-Background-Dark")
else
    dark:SetColorTexture(0, 0, 0, 0.85)
end
local border = confirm:CreateTexture(nil, "BACKGROUND", nil, -4)
border:SetAllPoints()
if Kit.AtlasExists("UI-DiamondDialogBox-Border") then border:SetAtlas("UI-DiamondDialogBox-Border") end
Kit.AddGlow(confirm, confirm, confirm:GetFrameLevel() + 2)
confirm.text = confirm:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
confirm.text:SetWidth(290)
confirm.text:SetPoint("TOP", 0, -16)

-- What Yes does, and who to tell when it closes.
local onYes, onConfirmClosed
local function CloseConfirm(resume)
    if not confirm:IsShown() then return end
    if not InCombatLockdown() then ClearOverrideBindings(confirm) end
    confirm:Hide()
    if onConfirmClosed then onConfirmClosed(resume) end
end

local function CreateDialogButton(name, key, fallback, label, onClick)
    local button = CreateFrame("Button", name, confirm)
    button:SetSize(120, 21)
    for state, file in pairs({ Normal = "Up", Pushed = "Down", Highlight = "Highlight" }) do
        local texture = button:CreateTexture(nil, "ARTWORK")
        texture:SetAllPoints()
        texture:SetTexture("Interface\\Buttons\\UI-DialogBox-Button-" .. file)
        texture:SetTexCoord(0, 1, 0, 0.71875)
        button["Set" .. state .. "Texture"](button, texture)
        if state == "Highlight" then texture:SetBlendMode("ADD") end
    end
    button.text = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    button.text:SetPoint("CENTER", 0, 1)
    -- Blizzard's glyph on a dialog button is 0.8 of its height.
    button.UpdateText = function() button.text:SetText(Kit.Prompt(key, label, 16, fallback)) end
    button:SetScript("OnClick", onClick)
    return button
end
local yes = CreateDialogButton("EquipmentManagerForGamepadConfirmYes", "PAD1", "A", ns.GameString("YES", "Yes"),
    function()
        if not InCombatLockdown() then onYes() end
        CloseConfirm(true)
    end)
local no = CreateDialogButton("EquipmentManagerForGamepadConfirmNo", "PAD2", "B", ns.GameString("NO", "No"),
    function() CloseConfirm(true) end)
yes:SetPoint("TOPRIGHT", confirm.text, "BOTTOM", -5, -9)
no:SetPoint("LEFT", yes, "RIGHT", 10, 0)
-- While it's up the other buttons do nothing, as under Blizzard's dialogs.
local nothing = CreateFrame("Button", "EquipmentManagerForGamepadConfirmNothing", UIParent)
local BLOCKED = { "PADDUP", "PADDDOWN", "PADDLEFT", "PADDRIGHT", "PAD3", "PAD4", MORE_KEY }

-- Asks `text`: A (or a click) on Yes runs answeredYes. closed(resume) runs
-- when the dialog goes away, whichever way, as for the menu.
function ns.OpenConfirm(text, answeredYes, closed)
    if InCombatLockdown() or confirm:IsShown() then return false end
    onYes, onConfirmClosed = answeredYes, closed
    confirm.text:SetText(text)
    yes.UpdateText()
    no.UpdateText()
    confirm:SetSize(320, 16 + (confirm.text:GetStringHeight() or 0) + 9 + 21 + 16)
    confirm:Show()
    SetOverrideBindingClick(confirm, true, "PAD1", yes:GetName(), "LeftButton")
    SetOverrideBindingClick(confirm, true, "PAD2", no:GetName(), "LeftButton")
    for _, key in ipairs(BLOCKED) do
        SetOverrideBindingClick(confirm, true, key, nothing:GetName(), "LeftButton")
    end
    return true
end

delete:SetScript("PreClick", function(self)
    if InCombatLockdown() then return end
    local button = set and ns.BlizzardSetButton(set.id)
    self:SetAttribute("clickbutton", button and button.DeleteButton or nil)
end)
delete:SetScript("PostClick", function()
    if InCombatLockdown() or not (set and menu:IsShown()) then return end
    if not ns.GameDialogShown() then
        local doomed = set
        ns.OpenConfirm(ns.SetQuestion(DELETE_DIALOG, "Are you sure you want to delete the equipment set %s?", doomed),
            function()
                if not ns.DeleteSet(doomed) then
                    ns.Message("Couldn't delete " .. doomed.name .. (ns.lastError and (": " .. ns.lastError) or "."), true)
                end
            end, onClosed)
    end
    CloseMenu(true)
end)

-- ---------------------------------------------------------------------------
-- For the set list
-- ---------------------------------------------------------------------------
-- Opens the menu for a set, beside its card: on the side with more room, as
-- Blizzard's menus do. closed(resume) runs when the menu, and again when our
-- dialog, goes away; ask ns.MoreMenuBusy() whether something is still up.
function ns.OpenMoreMenu(forSet, card, closed)
    if InCombatLockdown() or not forSet or menu:IsShown() then return false end
    set, onClosed = forSet, closed
    local width = 0
    for _, row in ipairs(rows) do width = math.max(width, row.text:GetStringWidth() or 0) end
    menu:SetSize(math.ceil(width) + WIDTH_PADDING + INSET_LEFT + INSET_RIGHT,
        INSET_TOP + #rows * ROW_HEIGHT + INSET_BOTTOM)
    menu:ClearAllPoints()
    local left, right, top = ns.UIRect(card)
    if not left then
        menu:SetPoint("CENTER", UIParent, "CENTER")
    elseif (left + right) / 2 > (UIParent:GetRight() or math.huge) / 2 then
        menu:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", left, top)
    else
        menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", right, top)
    end
    -- Its footer takes the place of the list's, which is hidden meanwhile.
    nav.legend:ClearAllPoints()
    nav.legend:SetPoint("TOPLEFT", ns.dockedList.nav.legend, "TOPLEFT")
    menu:Show()
    glow:ShowGlow()
    ns.Play("IG_MAINMENU_OPTION_CHECKBOX_ON")
    return true
end

-- Whether the menu or a Yes/No dialog (Blizzard's or ours) has the gamepad.
function ns.MoreMenuBusy()
    return menu:IsShown() or confirm:IsShown() or ns.GameDialogShown()
end

-- Closes our menu and dialog without handing the gamepad back.
function ns.CloseMoreMenu()
    CloseMenu(false)
    CloseConfirm(false)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:SetScript("OnEvent", ns.CloseMoreMenu)

ns.moreMenu = { frame = menu, nav = nav, rows = rows, confirm = confirm }
