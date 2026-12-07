local _, ns = ...

-- ---------------------------------------------------------------------------
-- Gamepad controls for Blizzard's New Set / Edit popup
-- ---------------------------------------------------------------------------
-- Blizzard's GearManagerPopupFrame (name box and icon grid, beside the
-- Character window) hides its Okay and Cancel buttons in gamepad mode and
-- expects whoever opens it to call GiveGamepadFocus, which New Set never
-- does (PaperDollFrame.lua: "FIXME ADD SUPPORT"). So with the gamepad UI on
-- it can't be finished without a mouse. While it's open, this gives it:
--   - a chevron on the icon under the cursor, moved with the D-pad over the
--     icons on screen (our own drawing; nothing of Blizzard's moves),
--   - A picks that icon, Y creates (or saves) the set, B cancels.
-- A, Y and B go to secure buttons that click Blizzard's own icon, Okay and
-- Cancel buttons, so the game runs Blizzard's code untainted, as for a key
-- bound to them. Addon code calling them would run the popup's close
-- (which hands Blizzard's gamepad cursor back) tainted.
-- Not done: scrolling the icon grid. Its scroll arrows act on mouse down,
-- not on a click, and scrolling it from addon code would taint the buttons
-- the secure clicks then press. The first icons are the gear you're wearing;
-- the mouse wheel still scrolls.
-- The name still needs a keyboard (or an on-screen one).
local Kit = ns.GamepadKit
local LEGEND_GLYPH_SIZE, LEGEND_SPACER = 34, "      "
local DIRECTIONS = { PADDUP = "up", PADDDOWN = "down", PADDLEFT = "left", PADDRIGHT = "right" }

local owner = CreateFrame("Frame", "EquipmentManagerForGamepadPopupNav", UIParent)
owner:SetFrameStrata("DIALOG")
local chevron = Kit.CreateChevron(owner)
local legend = Kit.CreateLegend(owner)
legend:SetFrameStrata("DIALOG")

local function Popup()
    return rawget(_G, "GearManagerPopupFrame")
end

-- Secure buttons that click a Blizzard button (set as "clickbutton", out of
-- combat). Registered for press and release: the click happens on one of
-- them (ActionButtonUseKeyDown), as for Blizzard's own action buttons.
local function SecureClicker(name)
    local button = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
    button:RegisterForClicks("AnyDown", "AnyUp")
    button:SetAttribute("type", "click")
    return button
end
local pick = SecureClicker("EquipmentManagerForGamepadPopupPick")
local create = SecureClicker("EquipmentManagerForGamepadPopupCreate")
local cancel = SecureClicker("EquipmentManagerForGamepadPopupCancel")

local cursor -- the icon button the chevron is on
local bound = false

-- The icon buttons fully on screen, from Blizzard's grid (read only).
local function VisibleIcons()
    local popup = Popup()
    local selector = popup and popup.IconSelector
    local box = selector and selector.ScrollBox
    if not (selector and selector.EnumerateButtons and box) then return {} end
    local top, bottom = box:GetTop(), box:GetBottom()
    local icons = {}
    for button in selector:EnumerateButtons() do
        if button:IsVisible() then
            local bTop, bBottom = button:GetTop(), button:GetBottom()
            if not (top and bottom and bTop and bBottom) or (bTop <= top + 1 and bBottom >= bottom - 1) then
                icons[#icons + 1] = button
            end
        end
    end
    return icons
end

local function Contains(icons, button)
    for _, icon in ipairs(icons) do if icon == button then return true end end
    return false
end

-- The icon Blizzard has selected, if it's on screen; else the first.
local function StartIcon(icons)
    local popup = Popup()
    local selected = popup and popup.IconSelector and popup.IconSelector.GetSelectedIndex
        and popup.IconSelector:GetSelectedIndex()
    for _, icon in ipairs(icons) do
        if selected and icon.GetSelectionIndex and icon:GetSelectionIndex() == selected then return icon end
    end
    return icons[1]
end

-- The nearest icon in a direction: along it first, then across.
local function Neighbor(from, direction, icons)
    local fx, fy = from:GetCenter()
    if not (fx and fy) then return nil end
    local size = from:GetHeight() or 36
    local best, bestScore
    for _, icon in ipairs(icons) do
        local x, y = icon:GetCenter()
        if icon ~= from and x and y then
            local along, across
            if direction == "right" then along, across = x - fx, math.abs(y - fy)
            elseif direction == "left" then along, across = fx - x, math.abs(y - fy)
            elseif direction == "up" then along, across = y - fy, math.abs(x - fx)
            else along, across = fy - y, math.abs(x - fx) end
            if along > size / 2 then
                local score = along + across * 3
                if not bestScore or score < bestScore then best, bestScore = icon, score end
            end
        end
    end
    return best
end

local function PromptText()
    local popup = Popup()
    local modes = rawget(_G, "IconSelectorPopupFrameModes")
    local isNew = not (modes and popup and popup.mode ~= modes.New)
    local action = isNew and ns.GameString("CREATE", "Create") or ns.GameString("SAVE", "Save")
    return table.concat({
        Kit.Prompt("PAD1", "Pick Icon", LEGEND_GLYPH_SIZE, "A"),
        Kit.Prompt("PAD4", action, LEGEND_GLYPH_SIZE, "Y"),
        Kit.Prompt("PAD2", ns.GameString("CANCEL", "Cancel"), LEGEND_GLYPH_SIZE, "B"),
    }, LEGEND_SPACER)
end

-- Places the chevron and points A at the icon under it (out of combat).
local function Refresh()
    local icons = VisibleIcons()
    if not (cursor and Contains(icons, cursor)) then cursor = StartIcon(icons) end
    if cursor then
        chevron:ClearAllPoints()
        chevron:SetPoint("RIGHT", cursor, "LEFT", 2, 0)
        chevron:Show()
    else
        chevron:Hide()
    end
    if not InCombatLockdown() then pick:SetAttribute("clickbutton", cursor) end
    legend.text:SetText(PromptText())
    legend:SetWidth(math.max(200, (legend.text:GetStringWidth() or 0) + 56))
end

-- D-pad: plain buttons that move the chevron.
local moves = {}
for key, direction in pairs(DIRECTIONS) do
    local button = CreateFrame("Button", "EquipmentManagerForGamepadPopup" .. direction, UIParent)
    button:RegisterForClicks("AnyDown")
    button:SetScript("OnClick", function()
        local icons = VisibleIcons()
        if not cursor then cursor = StartIcon(icons) end
        local nextIcon = cursor and Neighbor(cursor, direction, icons)
        if nextIcon then cursor = nextIcon end
        Refresh()
    end)
    moves[key] = button:GetName()
end
-- After a pick, Blizzard's selection changes; redraw once it has.
pick:SetScript("PostClick", function() C_Timer.After(0, Refresh) end)

local function Bind(on)
    if on == bound or InCombatLockdown() then return end
    bound = on
    ClearOverrideBindings(owner)
    if not on then return end
    local popup = Popup()
    local box = popup and popup.BorderBox
    create:SetAttribute("clickbutton", box and box.OkayButton)
    cancel:SetAttribute("clickbutton", box and box.CancelButton)
    for key, name in pairs(moves) do SetOverrideBindingClick(owner, true, key, name, "LeftButton") end
    SetOverrideBindingClick(owner, true, "PAD1", pick:GetName(), "LeftButton")
    SetOverrideBindingClick(owner, true, "PAD4", create:GetName(), "LeftButton")
    SetOverrideBindingClick(owner, true, "PAD2", cancel:GetName(), "LeftButton")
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
    sinceCheck = sinceCheck + elapsed
    if sinceCheck < 0.1 then return end
    sinceCheck = 0
    local ok, want = pcall(Wanted)
    want = ok and want
    if want then
        local popup = Popup()
        legend:ClearAllPoints()
        legend:SetPoint("TOPLEFT", popup, "BOTTOMLEFT", 0, -4)
        Bind(true)
        pcall(Refresh)
        legend:Show()
    elseif bound or legend:IsShown() then
        Bind(false)
        cursor = nil
        chevron:Hide()
        legend:Hide()
    end
end)
-- Override bindings can't change in combat; entering combat drops them.
owner:RegisterEvent("PLAYER_REGEN_DISABLED")
owner:SetScript("OnEvent", function()
    bound = false
    ClearOverrideBindings(owner)
    chevron:Hide()
    legend:Hide()
end)
ns.popupNav = { legend = legend, chevron = chevron, Refresh = Refresh }
