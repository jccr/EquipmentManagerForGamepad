local _, ns = ...

-- ---------------------------------------------------------------------------
-- Gamepad controls for Blizzard's New Set / Edit popup
-- ---------------------------------------------------------------------------
-- Blizzard's GearManagerPopupFrame (name box and icon grid, beside the
-- Character window) hides its Okay and Cancel buttons in gamepad mode and
-- expects whoever opens it to call GiveGamepadFocus, which New Set never
-- does (PaperDollFrame.lua: "FIXME ADD SUPPORT"). So with the gamepad UI on
-- it can't be finished without a mouse. While it's open, this gives it:
--   - our own icon grid over Blizzard's: the same icons in the same order
--     (the gear you're wearing first), with a chevron the D-pad moves, LB/RB
--     paging, and A picking an icon,
--   - Y creates the set (or saves the changes), B cancels; with no name
--     typed, a new set is named after your class (shown greyed in the box).
-- Why our own grid: Blizzard's can't be scrolled from addon code without
-- tainting its buttons (its scroll arrows act on mouse down, so a secure
-- click can't press them), and the taint would reach Blizzard's gamepad
-- bindings when the popup closes. Our grid touches nothing of Blizzard's.
-- Y and B both go to secure buttons that click Blizzard's Cancel, so the
-- game closes the popup with Blizzard's own code, untainted, as for a key
-- bound to it. After that, Y saves the set itself, as Blizzard's Okay
-- would (GearManagerPopupFrameMixin:OkayButton_OnClick): the name and the
-- icon are read from the popup (only read) before it closes, and
-- C_EquipmentSet.CreateEquipmentSet / ModifyEquipmentSet change only the
-- saved sets. What Blizzard's Okay would refuse (a name already taken, too
-- many sets) leaves the popup open with a message.
--
-- The More menu's "change name and icon" comes here too (ns.EditSetInPopup):
-- it opens the popup through New Set, and while it's open we treat it as
-- editing that set. The popup itself still thinks it's making a new one, and
-- Enter in its name box would create it. So a name box of our own covers
-- Blizzard's then, holding the set's name, and Enter in it only stops typing.
local Kit = ns.GamepadKit
local LEGEND_GLYPH_SIZE, LEGEND_SPACER = 34, "      "
-- Blizzard's grid (IconSelectorPopupFrameTemplate: 494x361, 10 across,
-- SelectorButtonTemplate 36x36 icons).
local COLUMNS, CELL, ICON_SIZE = 10, 47, 36
local ROWS = 7

local owner = CreateFrame("Frame", "EquipmentManagerForGamepadPopupNav", UIParent)
owner:SetFrameStrata("DIALOG")
local legend = Kit.CreateLegend(owner)
legend:SetFrameStrata("DIALOG")

local function Popup()
    return rawget(_G, "GearManagerPopupFrame")
end

-- ---------------------------------------------------------------------------
-- The icons: read from Blizzard's popup itself (its GetNumIcons and
-- GetIconByIndex, which only read its icon list), so they're the same icons
-- in the same order, under the same "All Icons / Spells / Items" filter.
-- Our own copy of the list came out different (2026-12-06).
-- ---------------------------------------------------------------------------
local function Count()
    local popup = Popup()
    if not (popup and popup.GetNumIcons and popup.iconDataProvider) then return 0 end
    local ok, count = pcall(popup.GetNumIcons, popup)
    return ok and type(count) == "number" and count or 0
end

local function Icon(index)
    local popup = Popup()
    if not (popup and popup.GetIconByIndex and popup.iconDataProvider) or index < 1 or index > Count() then
        return nil
    end
    local ok, texture = pcall(popup.GetIconByIndex, popup, index)
    return ok and texture or nil
end

local function Filter()
    local popup = Popup()
    return popup and popup.GetIconFilter and popup:GetIconFilter()
end

-- ---------------------------------------------------------------------------
-- Our grid, over Blizzard's
-- ---------------------------------------------------------------------------
local grid = CreateFrame("Frame", "EquipmentManagerForGamepadIconGrid", owner)
grid:SetFrameStrata("DIALOG")
grid:EnableMouse(true)
grid:Hide()
local gridBg = grid:CreateTexture(nil, "BACKGROUND")
gridBg:SetAllPoints()
gridBg:SetColorTexture(0.04, 0.03, 0.02, 1)
local chevron = Kit.CreateChevron(grid)
-- Where in the list the grid starts (a row's first icon), the chevron is,
-- and the icon picked (nil: Blizzard's own selection stands).
local top, cursor, picked = 1, 1, nil
local cells = {}
-- The set the More menu opened the popup for ({ id, name, icon }), or nil.
local editing

-- A thin scroll position bar at the right.
local track = grid:CreateTexture(nil, "ARTWORK")
track:SetColorTexture(1, 1, 1, 0.08)
track:SetPoint("TOPRIGHT", -6, -6)
track:SetPoint("BOTTOMRIGHT", -6, 6)
track:SetWidth(4)
local thumb = grid:CreateTexture(nil, "OVERLAY")
thumb:SetColorTexture(1, 0.82, 0, 0.8)
thumb:SetWidth(4)
-- The right stick scrolls; Blizzard's hint for that rides on the thumb, as
-- on its own scrolling lists (GamepadScrollBarHintTemplate: 32x32, its art
-- 8 out on every side, centered on the thumb).
local stickHint = CreateFrame("Frame", nil, grid)
stickHint:SetSize(32, 32)
stickHint:SetFrameLevel(grid:GetFrameLevel() + 5)
stickHint:SetPoint("CENTER", thumb, "CENTER")
local stickHintArt = stickHint:CreateTexture(nil, "ARTWORK", nil, 1)
stickHintArt:SetPoint("TOPLEFT", -8, 8)
stickHintArt:SetPoint("BOTTOMRIGHT", 8, -8)
if Kit.AtlasExists("gamepad-xbox1-stick-updown-flat-normal") then
    stickHintArt:SetAtlas("gamepad-xbox1-stick-updown-flat-normal")
end

-- Our pick, drawn over Blizzard's "Currently Selected" icon.
local preview = CreateFrame("Frame", nil, owner)
preview:SetFrameStrata("DIALOG")
preview:Hide()
local previewIcon = preview:CreateTexture(nil, "ARTWORK")
previewIcon:SetAllPoints()

local Draw

local function PickIndex(index)
    picked = Icon(index)
    cursor = index
    if Draw then Draw() end
end

for i = 1, COLUMNS * ROWS do
    local cell = CreateFrame("Button", nil, grid)
    cell:SetSize(ICON_SIZE, ICON_SIZE)
    local col, row = (i - 1) % COLUMNS, math.floor((i - 1) / COLUMNS)
    cell:SetPoint("TOPLEFT", grid, "TOPLEFT", 6 + col * CELL, -6 - row * CELL)
    local slot = cell:CreateTexture(nil, "BACKGROUND")
    slot:SetTexture("Interface\\Buttons\\UI-EmptySlot-Disabled")
    slot:SetTexCoord(0.140625, 0.84375, 0.140625, 0.84375)
    slot:SetSize(45, 45)
    slot:SetPoint("CENTER", 0, -1)
    cell.icon = cell:CreateTexture(nil, "ARTWORK")
    cell.icon:SetAllPoints()
    cell.selected = cell:CreateTexture(nil, "OVERLAY")
    cell.selected:SetAllPoints()
    cell.selected:SetTexture("Interface\\Buttons\\CheckButtonHilight")
    cell.selected:SetBlendMode("ADD")
    cell.selected:Hide()
    local highlight = cell:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    highlight:SetBlendMode("ADD")
    cell:SetScript("OnClick", function(self) if self.index then PickIndex(self.index) end end)
    cells[i] = cell
end

local function MaxTop()
    local rows = math.ceil(Count() / COLUMNS)
    return math.max(1, (rows - ROWS) * COLUMNS + 1)
end

-- Keeps the chevron's row on screen.
local function ScrollToCursor()
    if cursor < top then
        top = cursor - (cursor - 1) % COLUMNS
    elseif cursor >= top + COLUMNS * ROWS then
        top = cursor - (cursor - 1) % COLUMNS - COLUMNS * (ROWS - 1)
    end
    top = math.max(1, math.min(top, MaxTop()))
end

Draw = function()
    ScrollToCursor()
    for i, cell in ipairs(cells) do
        local index = top + i - 1
        local texture = Icon(index)
        cell.index = texture and index or nil
        cell.icon:SetTexture(texture)
        cell:SetShown(texture ~= nil)
        cell.selected:SetShown(texture ~= nil and picked ~= nil and texture == picked)
        if index == cursor then
            chevron:ClearAllPoints()
            chevron:SetPoint("RIGHT", cell, "LEFT", 2, 0)
            chevron:Show()
        end
    end
    local maxTop = MaxTop()
    local height = track:GetHeight() or 0
    if height > 0 and maxTop > 1 then
        local share = math.min(1, ROWS * COLUMNS / math.max(1, Count()))
        local thumbHeight = math.max(12, height * share)
        thumb:SetHeight(thumbHeight)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", track, "TOP", 0, -(height - thumbHeight) * ((top - 1) / (maxTop - 1)))
        thumb:Show()
        stickHint:Show()
    else
        thumb:Hide()
        stickHint:Hide()
    end
    previewIcon:SetTexture(picked)
    preview:SetShown(picked ~= nil)
end

local function Move(direction)
    local count = Count()
    if direction == "left" then
        if (cursor - 1) % COLUMNS > 0 then cursor = cursor - 1 end
    elseif direction == "right" then
        if (cursor - 1) % COLUMNS < COLUMNS - 1 and cursor < count then cursor = cursor + 1 end
    elseif direction == "up" then
        if cursor > COLUMNS then cursor = cursor - COLUMNS end
    elseif direction == "down" then
        cursor = math.min(count, cursor + COLUMNS)
    elseif direction == "pageup" then
        cursor = math.max(1 + (cursor - 1) % COLUMNS, cursor - COLUMNS * ROWS)
        top = math.max(1, top - COLUMNS * ROWS)
    elseif direction == "pagedown" then
        cursor = math.min(count, cursor + COLUMNS * ROWS)
        top = math.min(MaxTop(), top + COLUMNS * ROWS)
    end
    Draw()
end

-- Scrolls whole rows; the chevron moves with the icons.
local function ScrollRows(rows)
    local newTop = math.max(1, math.min(MaxTop(), top + rows * COLUMNS))
    local moved = newTop - top
    if moved == 0 then return end
    top = newTop
    cursor = math.max(1, math.min(Count(), cursor + moved))
    Draw()
end

-- The right stick ("Camera" in the game's stick names): the grid takes it
-- while it's up (EnableGamePadStick, as Blizzard's own stick listener does,
-- InputAxisBinding.lua), so the camera stays still; OnGamePadStick reports
-- where it is.
local STICK_DEADZONE, STICK_ROWS_PER_SECOND = 0.25, 14
local stickY = 0
grid:SetScript("OnGamePadStick", function(_, stick, _, y)
    if stick == "Camera" then stickY = type(y) == "number" and not Kit.IsSecret(y) and y or 0 end
end)
grid:SetScript("OnShow", function(self)
    stickY = 0
    if self.EnableGamePadStick then self:EnableGamePadStick(true) end
end)
grid:SetScript("OnHide", function(self)
    stickY = 0
    if self.EnableGamePadStick then self:EnableGamePadStick(false) end
end)
local function RightStickY() return stickY end

local stickRows = 0
local function StickScroll(elapsed)
    local ok, y = pcall(RightStickY)
    y = ok and y or 0
    if math.abs(y) < STICK_DEADZONE then
        stickRows = 0
        return
    end
    -- Stick up scrolls up; faster the further it's pushed.
    local strength = (math.abs(y) - STICK_DEADZONE) / (1 - STICK_DEADZONE)
    stickRows = stickRows + strength * STICK_ROWS_PER_SECOND * elapsed
    local whole = math.floor(stickRows)
    if whole >= 1 then
        stickRows = stickRows - whole
        ScrollRows(y > 0 and -whole or whole)
    end
end

-- ---------------------------------------------------------------------------
-- Input
-- ---------------------------------------------------------------------------
local function SecureClicker(name)
    local button = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
    button:RegisterForClicks("AnyDown", "AnyUp")
    button:SetAttribute("type", "click")
    return button
end
local create = SecureClicker("EquipmentManagerForGamepadPopupCreate")
local cancel = SecureClicker("EquipmentManagerForGamepadPopupCancel")

-- Plain buttons for the keys that only drive our grid.
local KEYS = {
    PADDUP = "up", PADDDOWN = "down", PADDLEFT = "left", PADDRIGHT = "right",
    PADLSHOULDER = "pageup", PADRSHOULDER = "pagedown", PAD1 = "pick",
}
local plain = {}
for key, action in pairs(KEYS) do
    local button = CreateFrame("Button", "EquipmentManagerForGamepadPopup" .. action, UIParent)
    button:RegisterForClicks("AnyDown")
    button:SetScript("OnClick", function()
        if action == "pick" then PickIndex(cursor) else Move(action) end
    end)
    plain[key] = button:GetName()
end

-- ---------------------------------------------------------------------------
-- Saving
-- ---------------------------------------------------------------------------
local function Modes()
    return rawget(_G, "IconSelectorPopupFrameModes") or { New = 1, Edit = 2 }
end

local function IsNew(popup)
    if editing then return false end
    return not (popup and popup.mode ~= nil and popup.mode ~= Modes().New)
end

-- Our name box, over Blizzard's while editing from the More menu. Blizzard's
-- draws the border under it (IconSelectorPopupFrameTemplate: ChatFontNormal,
-- 16 letters).
local nameBox = CreateFrame("EditBox", "EquipmentManagerForGamepadNameBox", owner)
nameBox:SetAutoFocus(false)
nameBox:SetFontObject("ChatFontNormal")
nameBox:SetMaxLetters(16)
nameBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
nameBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
nameBox:Hide()

local function TypedName(popup)
    local box = popup and popup.BorderBox
    local edit = editing and nameBox or box and box.IconSelectorEditBox
    local ok, text = pcall(function() return edit:GetText() end)
    if not ok or type(text) ~= "string" then return "" end
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Your class's name ("Shaman"), then "Shaman 2" and on if that's taken.
-- (The spec's name can't be read on this client: the game returns none.)
local function SuggestedName()
    local base
    base = base or UnitClass("player") or "Set"
    local name, n = base, 1
    while C_EquipmentSet.GetEquipmentSetID(name) do
        n = n + 1
        name = base .. " " .. n
    end
    return name
end

-- The name a save would use: typed, else (new set) the suggestion, else
-- (editing) the set's own.
local function NameToSave(popup)
    local typed = TypedName(popup)
    if typed ~= "" then return typed end
    if IsNew(popup) then return SuggestedName() end
    return editing and editing.name or popup.origName
end

local function SelectedIcon(popup)
    if picked ~= nil then return picked end
    local area = popup.BorderBox and popup.BorderBox.SelectedIconArea
    local button = area and area.SelectedIconButton
    local ok, texture = pcall(function() return button:GetIconTexture() end)
    return ok and texture or nil
end

local NAME_TAKEN = ns.GameString("EQUIPMENT_SETS_CANT_RENAME", "An equipment set with that name already exists.")

-- What Y would do, or nil and why not (Blizzard's Okay refuses the same).
local function PlanSave(popup)
    local name = NameToSave(popup)
    if type(name) ~= "string" or name == "" then return nil end
    local existing = C_EquipmentSet.GetEquipmentSetID(name)
    if IsNew(popup) then
        if existing then
            return nil, NAME_TAKEN
        end
        local max = rawget(_G, "MAX_EQUIPMENT_SETS_PER_PLAYER")
        if max and C_EquipmentSet.GetNumEquipmentSets() >= max then
            return nil, ns.GameString("EQUIPMENT_SETS_TOO_MANY", "You cannot create any more new equipment sets.")
        end
        return { new = true, name = name, icon = SelectedIcon(popup) }
    end
    local id
    if editing then
        id = editing.id
    else
        id = popup.origName and C_EquipmentSet.GetEquipmentSetID(popup.origName)
    end
    if not id then return nil end
    if existing and existing ~= id then
        return nil, NAME_TAKEN
    end
    return { id = id, name = name, icon = SelectedIcon(popup) }
end

local function Save(job)
    local ok, err
    if job.new then
        ok, err = pcall(C_EquipmentSet.CreateEquipmentSet, job.name, job.icon)
    else
        ok, err = pcall(C_EquipmentSet.ModifyEquipmentSet, job.id, job.name, job.icon)
    end
    if not ok then
        ns.lastError = tostring(err)
        ns.SetFailed(job)
    end
end

-- Y: the plan is made before the click (the popup still open); the click
-- closes the popup through Blizzard's Cancel; then the set is saved. A
-- refused save clicks nothing, so the popup stays open.
local pending
create:SetScript("PreClick", function(self)
    if InCombatLockdown() then return end
    local popup = Popup()
    local job, why
    if popup and popup:IsShown() then job, why = PlanSave(popup) end
    pending = job
    local box = popup and popup.BorderBox
    self:SetAttribute("clickbutton", job and box and box.CancelButton or nil)
    if why then ns.Message(why, true) end
end)
create:SetScript("PostClick", function()
    local job = pending
    pending = nil
    local popup = Popup()
    if job and not (popup and popup:IsShown()) then Save(job) end
end)

-- The suggested name, greyed in the empty name box (ours, over it).
local placeholder = owner:CreateFontString(nil, "OVERLAY", "GameFontDisable")
placeholder:Hide()
local function UpdatePlaceholder()
    local popup = Popup()
    local edit = popup and popup.BorderBox and popup.BorderBox.IconSelectorEditBox
    if not (edit and grid:IsShown() and IsNew(popup) and TypedName(popup) == "") then
        placeholder:Hide()
        return
    end
    placeholder:ClearAllPoints()
    placeholder:SetPoint("LEFT", edit, "LEFT", 6, 0)
    placeholder:SetText(SuggestedName())
    placeholder:Show()
end

local bound = false
local function Bind(on)
    if on == bound or InCombatLockdown() then return end
    bound = on
    ClearOverrideBindings(owner)
    if not on then return end
    local popup = Popup()
    local box = popup and popup.BorderBox
    cancel:SetAttribute("clickbutton", box and box.CancelButton)
    for key, name in pairs(plain) do SetOverrideBindingClick(owner, true, key, name, "LeftButton") end
    SetOverrideBindingClick(owner, true, "PAD4", create:GetName(), "LeftButton")
    SetOverrideBindingClick(owner, true, "PAD2", cancel:GetName(), "LeftButton")
end

local function PromptText()
    local popup = Popup()
    local action = IsNew(popup) and ns.GameString("COMMUNITIES_CREATE", "Create") or ns.GameString("SAVE", "Save")
    return table.concat({
        Kit.Glyph("PADLSHOULDER", LEGEND_GLYPH_SIZE, "LB") .. Kit.Glyph("PADRSHOULDER", LEGEND_GLYPH_SIZE, "RB") .. " "
            .. ns.GameString("FRAME_ACTION_CHANGE_PAGE", "Change Page"),
        Kit.Prompt("PAD1", ns.GameString("ACTION_LABEL_SELECT", "Select"), LEGEND_GLYPH_SIZE, "A"),
        Kit.Prompt("PAD4", action, LEGEND_GLYPH_SIZE, "Y"),
        Kit.Prompt("PAD2", ns.GameString("CANCEL", "Cancel"), LEGEND_GLYPH_SIZE, "B"),
    }, LEGEND_SPACER)
end

local shownFilter

-- The set's name in our box, selected so typing replaces it, and its icon
-- picked, as Blizzard's Edit does (GearManagerPopupFrameMixin:Update).
local function OpenEditing(popup)
    picked = editing.icon
    local ok, index = pcall(popup.GetIndexOfIcon, popup, editing.icon)
    if ok and type(index) == "number" then cursor = index end
    local edit = popup.BorderBox and popup.BorderBox.IconSelectorEditBox
    if not edit then return end
    nameBox:ClearAllPoints()
    nameBox:SetAllPoints(edit)
    -- Reopened after combat: what you typed stays.
    if not editing.named then
        editing.named = true
        nameBox:SetText(editing.name)
    end
    nameBox:Show()
    nameBox:SetFocus()
    nameBox:HighlightText()
end

-- From the More menu, just before it opens the popup.
function ns.EditSetInPopup(set)
    editing = set and { id = set.id, name = set.name, icon = set.icon } or nil
end

local function Open(popup)
    picked = nil
    shownFilter = Filter()
    local selected = popup.GetSelectedIndex and popup:GetSelectedIndex()
    cursor = type(selected) == "number" and selected or 1
    top = 1
    if editing then OpenEditing(popup) end
    grid:ClearAllPoints()
    grid:SetAllPoints(popup.IconSelector or popup)
    local area = popup.BorderBox and popup.BorderBox.SelectedIconArea
    if area and area.SelectedIconButton then
        preview:ClearAllPoints()
        preview:SetAllPoints(area.SelectedIconButton)
    end
    legend:ClearAllPoints()
    legend:SetPoint("TOPLEFT", popup, "BOTTOMLEFT", 0, -4)
    legend.text:SetText(PromptText())
    legend:SetWidth(math.max(200, (legend.text:GetStringWidth() or 0) + 56))
    grid:Show()
    legend:Show()
    Draw()
    UpdatePlaceholder()
    -- The bar's height is known once the grid has been laid out.
    C_Timer.After(0, function() if grid:IsShown() then Draw() end end)
end

local function Close()
    Bind(false)
    nameBox:Hide()
    grid:Hide()
    preview:Hide()
    legend:Hide()
    placeholder:Hide()
    picked = nil
end

-- Blizzard's own test for the gamepad UI.
local function GamepadUIOn()
    local inputUtil = rawget(_G, "InputUtil")
    if inputUtil and inputUtil.IsGamepadUIEnabled then
        local ok, on = pcall(inputUtil.IsGamepadUIEnabled)
        if ok then return ns.Readable(on) == true end
    end
    return false
end

local function Wanted()
    local popup = Popup()
    return popup ~= nil and popup:IsShown() and GamepadUIOn() and Kit.IsGamepadActive() and not InCombatLockdown()
end

local sinceCheck = 0
owner:SetScript("OnUpdate", function(_, elapsed)
    if grid:IsShown() then StickScroll(elapsed) end
    sinceCheck = sinceCheck + elapsed
    if sinceCheck < 0.1 then return end
    sinceCheck = 0
    -- Editing lasts as long as the popup is open.
    local popup = Popup()
    if editing and not (popup and popup:IsShown()) then editing = nil end
    local ok, want = pcall(Wanted)
    want = ok and want
    if want and not grid:IsShown() then
        local opened = pcall(Open, Popup())
        if opened then Bind(true) else Close() end
    elseif not want and grid:IsShown() then
        Close()
    elseif want then
        UpdatePlaceholder()
    end
    if want and grid:IsShown() and Filter() ~= shownFilter then
        -- Blizzard's filter dropdown changed the list: start over at the top.
        shownFilter = Filter()
        top, cursor = 1, 1
        Draw()
    end
end)
-- Override bindings can't change in combat; entering combat drops them.
owner:RegisterEvent("PLAYER_REGEN_DISABLED")
owner:SetScript("OnEvent", function()
    bound = false
    ClearOverrideBindings(owner)
    nameBox:Hide()
    grid:Hide()
    preview:Hide()
    legend:Hide()
    placeholder:Hide()
end)
ns.popupNav = {
    legend = legend, chevron = chevron, grid = grid, placeholder = placeholder, nameBox = nameBox,
    State = function() return top, cursor, picked, Count() end,
}
