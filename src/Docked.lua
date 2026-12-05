local _, ns = ...

-- ---------------------------------------------------------------------------
-- The set list on the Character window's Equipment Manager tab
-- ---------------------------------------------------------------------------
-- With the gamepad UI on, Blizzard's own list in that tab stays empty (its
-- ScrollBox measured 0x352 in game, 2026-12-05: gamepad mode re-anchors it
-- with one point and a height, PaperDollEquipmentManagerPaneMixin:
-- InitializeGamepad). This covers that empty list with ours, from the moment
-- the tab opens until it closes. It stops above Blizzard's New Set button,
-- which keeps working as the game's own.
--
-- Why DIALOG strata: a panel over the tab in the Character window's strata
-- (MEDIUM) drew nothing but the chevron (TOOLTIP strata), even at a level
-- above every frame in the window (521 vs 511), while the same list drew in
-- DIALOG beside the window (seen in game, 2026-12-05). Why MEDIUM failed is
-- unknown: ForeverBank's MEDIUM window does draw over the tab.
--
-- Nothing of Blizzard's is changed or hooked: a 0.1 s watcher on our own
-- frame reads whether the tab is visible, and our panel is only anchored to
-- the Character window. Hooking or adding to Blizzard's gamepad frames (a new
-- sidebar tab, say) taints its gamepad layer until /reload.
--
-- Who has the gamepad: Blizzard's gamepad UI drives the Character window with
-- priority override bindings on UIParent. Ours, set on our own frame while
-- the list has focus, win over them (verified in game, 2026-12-05: the D-pad
-- moved our chevron with the Character window open). So the list has focus
-- only while it should:
--   - when the tab opens (Blizzard has nothing else to focus there),
--   - D-pad Left from a set, or B, hands the gamepad back to the Character
--     window (our bindings are cleared; LB/RB were never ours, so switching
--     tabs always works and hides the list),
--   - the Show Gear Sets binding brings focus back.
local Kit = ns.GamepadKit
local HINT_HEIGHT = 26
local HINT_GLYPH_SIZE = 22
-- Blizzard's tab (PaperDollFrame.xml, EquipmentManagerPane, 233x404 in
-- game): New Set is 34 tall at 50 above the bottom, so the panel ends 88
-- above the bottom. The pane's border is about 4 wide; the list sits inside.
local NEW_SET_CLEARANCE = 88
local INSET = 4
local LIST_TOP = 8
local LIST_WIDTH = 225
local EMPTY_TEXT = "No saved sets yet.\n\nSave the gear you're wearing with New Set below."

local panel = CreateFrame("Frame", "GearSetsForGamepadDocked", UIParent)
panel:SetSize(233, 316)
panel:SetFrameStrata("DIALOG")
panel:EnableMouse(true)
panel:Hide()
-- Covers Blizzard's empty list (and anything under the tab, like a bank
-- window), in the dark of the tab's own background.
local background = panel:CreateTexture(nil, "BACKGROUND")
background:SetPoint("TOPLEFT", INSET, -INSET)
background:SetPoint("BOTTOMRIGHT", -INSET, 0)
background:SetColorTexture(0.03, 0.03, 0.03, 0.96)

-- FocusNav runs on this layer: shown means the list has the gamepad. Its
-- glow outlines the panel, so you can see which side has the D-pad.
local focus = CreateFrame("Frame", "GearSetsForGamepadDockedFocus", panel)
focus:SetAllPoints(panel)
focus:Hide()

local hint = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
hint:SetPoint("BOTTOM", panel, "BOTTOM", 0, 6)
hint:Hide()

local list, Focus, Release, ArmUp
-- Whether D-pad Up is ours while Blizzard's cursor is on New Set.
local upArmed = false

-- Under the list while it doesn't have the gamepad: how to get back in.
local function UpdateHint()
    if not panel:IsShown() or focus:IsShown() or not Kit.IsGamepadActive() or (list and list.count == 0) then
        hint:Hide()
        return
    end
    local key = GetBindingKey and GetBindingKey(ns.TOGGLE_BINDING)
    if upArmed then
        hint:SetText(Kit.Glyph("PADDUP", HINT_GLYPH_SIZE, "Up") .. " Back to Your Sets")
    elseif key then
        hint:SetText(Kit.BindingGlyph(key, HINT_GLYPH_SIZE, GetBindingText and GetBindingText(key) or key)
            .. " Choose a Set")
    else
        -- No key: Up from New Set is the way back in.
        hint:Hide()
        return
    end
    hint:Show()
end
ns.UpdateDockedHint = UpdateHint
ns.dockedHint = hint

list = ns.CreateSetList({
    parent = panel,
    navWindow = focus,
    emptyText = EMPTY_TEXT,
    width = LIST_WIDTH,
    -- B hands the gamepad back to the Character window.
    backLabel = ns.GameString("BACK", "Back"),
    onClose = function() Release() end,
    onLeft = function() Release() end,
    -- Left, Up from the first set and Down from the last hand the gamepad
    -- back (see Release). Right stays on the set.
    onDownFromLast = function() Release() end,
    onUpFromFirst = function() Release() end,
    -- Clicking a set gives the list the gamepad, on that set.
    onRowClick = function(index) Focus(index) end,
    -- The bind prompt takes the gamepad while it's up; the list gets it
    -- back on the same set if the tab is still open.
    onBind = function(set)
        focus:Hide()
        local function Resume()
            if panel:IsShown() then Focus(list.selected) else UpdateHint() end
        end
        if not ns.BindSet(set, Resume) then Resume() end
    end,
})
ns.dockedList = list
list.scroll:SetPoint("TOP", panel, "TOP", 0, -LIST_TOP)

-- The cards scroll when they don't all fit above the hint.
local function Layout()
    local room = panel:GetHeight() - LIST_TOP - HINT_HEIGHT
    list.scroll:SetHeight(math.max(ns.ROW_PITCH, math.min(list:Height(), room)))
    list:UpdateScroll()
end

-- Gives the list the gamepad (out of combat, with sets to choose from).
Focus = function(startItem)
    if InCombatLockdown() or not panel:IsShown() or not Kit.IsGamepadActive() or list.count == 0 then
        return false
    end
    if not focus:IsShown() then
        ArmUp(false)
        list.nav:SetStartItem(list:ItemShown(startItem) and startItem or list:StartItem())
        focus:Show()
    end
    UpdateHint()
    return true
end

-- Hands the gamepad back to the Character window: Blizzard's own cursor
-- takes over, where it last was (Down past the last set does this too, but
-- the cursor doesn't land on New Set: seen in game, 2026-12-05). Our chevron
-- can't go to New Set itself: pressing it from addon code would open
-- Blizzard's popup tainted, and its gamepad layer with it. Moving Blizzard's
-- cursor (SmartNavigation:SelectButton) from addon code would taint it too.
Release = function()
    focus:Hide()
    UpdateHint()
end

-- ---------------------------------------------------------------------------
-- Following the Character window
-- ---------------------------------------------------------------------------
local function Pane()
    local paperDoll = rawget(_G, "PaperDollFrame")
    return paperDoll and paperDoll.EquipmentManagerPane
end

-- Blizzard's own test for the gamepad UI, else a connected gamepad.
local function GamepadUIOn()
    local inputUtil = rawget(_G, "InputUtil")
    if inputUtil and inputUtil.IsGamepadUIEnabled then
        local ok, on = pcall(inputUtil.IsGamepadUIEnabled)
        if ok then return ns.Readable(on) == true end
    end
    return Kit.IsGamepadActive()
end

-- ---------------------------------------------------------------------------
-- Up from New Set, back into the list
-- ---------------------------------------------------------------------------
-- Blizzard's cursor can't reach our panel, so while it rests on New Set,
-- D-pad Up is ours: an override binding on our own frame, which wins over
-- Blizzard's (verified 2026-12-05). We only read where its cursor is
-- (SmartNavigation:GetCurrentButton, Blizzard_GamepadSmartNavigation);
-- nothing of it is hooked or changed.
local backIn = CreateFrame("Button", "GearSetsForGamepadDockedBackIn", panel)
backIn:SetScript("OnClick", function() Focus(list.count) end)

local function NewSetHasCursor()
    local nav, pane = rawget(_G, "SmartNavigation"), Pane()
    if not (nav and nav.GetCurrentButton and pane and pane.NewSet) then return false end
    local ok, button = pcall(nav.GetCurrentButton, nav)
    return ok and ns.Readable(button) == pane.NewSet
end
ns.NewSetHasCursor = NewSetHasCursor

-- Override bindings can't change in combat; entering combat drops it.
ArmUp = function(want)
    if want == upArmed or InCombatLockdown() then return end
    upArmed = want
    if want then
        SetOverrideBindingClick(backIn, true, "PADDUP", backIn:GetName())
    else
        ClearOverrideBindings(backIn)
    end
    UpdateHint()
end
backIn:RegisterEvent("PLAYER_REGEN_DISABLED")
backIn:SetScript("OnEvent", function() ArmUp(false) end)

local function ShouldDock()
    if not ns.DB().dockInCharacter then return false end
    local pane = Pane()
    if not (pane ~= nil and pane:IsVisible() and GamepadUIOn()) then return false end
    -- Blizzard's New Set / Edit popup has the gamepad while it's open: step aside.
    local popup = rawget(_G, "GearManagerPopupFrame")
    return not (popup and popup:IsShown())
end

local function Dock()
    local pane = Pane()
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", pane, "TOPLEFT")
    panel:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, NEW_SET_CLEARANCE)
    -- The legend goes under the Character window's right side: right under
    -- the panel it would cover New Set.
    list.nav.legend:ClearAllPoints()
    list.nav.legend:SetPoint("TOP", pane, "BOTTOM", 0, -10)
    list:Populate(true)
    Layout()
    panel:Show()
    -- One list at a time.
    if ns.window and ns.window:IsShown() then ns.window:Hide() end
    if not Focus() then UpdateHint() end
end

local function Undock()
    ArmUp(false)
    focus:Hide()
    panel:Hide()
    ns.HideTooltip()
end

local watcher = CreateFrame("Frame")
local sinceCheck = 0
watcher:SetScript("OnUpdate", function(_, elapsed)
    sinceCheck = sinceCheck + elapsed
    if sinceCheck < 0.1 then return end
    sinceCheck = 0
    local ok, want = pcall(ShouldDock)
    if not ok then
        ns.lastError = tostring(want)
        want = false
    end
    if want and not panel:IsShown() then
        local docked, err = pcall(Dock)
        if not docked then ns.lastError = tostring(err) end
    elseif not want and panel:IsShown() then
        Undock()
    end
    if panel:IsShown() and not focus:IsShown() and list.count > 0 then
        local read, onNewSet = pcall(NewSetHasCursor)
        ArmUp(read and onNewSet)
    else
        ArmUp(false)
    end
end)

-- ---------------------------------------------------------------------------
-- For the rest of the addon
-- ---------------------------------------------------------------------------
-- The Show Gear Sets binding while docked: into the list, or back out.
-- Returns false when the list isn't docked (the binding opens the window).
function ns.DockedToggle()
    if not panel:IsShown() then return false end
    if focus:IsShown() then Release() else Focus() end
    return true
end

function ns.RefreshDocked()
    if not panel:IsShown() then return end
    list:Refresh()
    Layout()
    if list.count == 0 and focus:IsShown() then Release() end
    UpdateHint()
end

function ns.DockedState()
    if not panel:IsShown() then return "not shown" end
    return focus:IsShown() and "shown, has the gamepad" or "shown, gamepad with the Character window"
end

-- What the watcher sees, for /gearsets status: the tab, the gamepad UI, and
-- the sizes of the tab, Blizzard's list and our panel.
local function Size(frame)
    if not (frame and frame.GetSize) then return "none" end
    local ok, width, height = pcall(frame.GetSize, frame)
    width, height = ok and ns.Readable(width), ok and ns.Readable(height)
    if not (width and height) then return "?" end
    return string.format("%dx%d", width, height)
end

-- One frame's drawing state: visible, rect (left,bottom width x height),
-- strata/level and effective alpha. For /gearsets debug.
local function Describe(frame)
    if not frame then return "none" end
    local function Number(value) value = ns.Readable(value) return type(value) == "number" and value or nil end
    local ok, left, bottom, width, height = pcall(frame.GetRect, frame)
    local rect = "no rect"
    if ok and Number(left) and Number(bottom) and Number(width) and Number(height) then
        rect = string.format("%d,%d %dx%d", left, bottom, width, height)
    end
    local alpha = frame.GetEffectiveAlpha and Number(frame:GetEffectiveAlpha())
    return string.format("%s, %s, %s/%s, alpha %s", frame:IsVisible() and "visible" or (frame:IsShown() and
        "shown but not visible" or "hidden"), rect, tostring(frame:GetFrameStrata()), tostring(frame:GetFrameLevel()),
        alpha and string.format("%.2f", alpha) or "?")
end

function ns.DockedDebugLines()
    local row = list.rows[1]
    return {
        "Character window: " .. Describe(rawget(_G, "CharacterFrame")),
        "Equipment Manager tab: " .. Describe(Pane()),
        "Our side panel: " .. Describe(panel),
        "Our list (scroll): " .. Describe(list.scroll),
        "Our rows (content): " .. Describe(list.content),
        "First set row: " .. Describe(row) .. (row.set and (" = " .. row.set.name) or " (no set)"),
        "Chevron: " .. Describe(list.nav.chevron),
        "Window list (scroll): " .. Describe(ns.windowList and ns.windowList.scroll),
    }
end

function ns.DockedDiagnostics()
    local pane = Pane()
    local visible = pane and pane:IsVisible()
    local read, onNewSet = pcall(NewSetHasCursor)
    return string.format("Equipment Manager tab: %s, gamepad UI: %s, tab %s, Blizzard's list %s, our panel %s,"
        .. " Blizzard's cursor on New Set: %s", pane and (visible and "open" or "closed") or "not found",
        GamepadUIOn() and "on" or "off", Size(pane), Size(pane and pane.ScrollBox), Size(panel),
        read and (onNewSet and "yes" or "no") or "?")
end

-- Turning the option off undocks at once (the watcher would within 0.1 s).
function ns.ApplyDockSetting()
    if not ns.DB().dockInCharacter and panel:IsShown() then Undock() end
end
