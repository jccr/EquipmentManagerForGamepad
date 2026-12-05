local _, ns = ...

-- ---------------------------------------------------------------------------
-- The set list beside the Character window, with its Equipment Manager tab
-- ---------------------------------------------------------------------------
-- With the gamepad UI on, Blizzard's own list in that tab stays empty (its
-- ScrollBox measured 0x352 in game, 2026-12-05: gamepad mode re-anchors it
-- with one point and a height, PaperDollEquipmentManagerPaneMixin:
-- InitializeGamepad). This shows ours in a side panel, from the moment the
-- tab opens until it closes, past the window's LB/RB tab column.
--
-- Why beside it and not inside the tab: a panel over the tab, in the
-- Character window's strata (MEDIUM), drew nothing but the chevron (TOOLTIP
-- strata), even at a level above every frame in the window (521 vs 511),
-- while the same list drew in its own DIALOG-strata window (seen in game,
-- 2026-12-05). So the side panel is a dialog like that window.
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
local HINT_HEIGHT = 30
local HINT_GLYPH_SIZE = 22
local PADDING, TOP = 24, 44
-- Past the Character window's gamepad tab column (LB/RB), about 55 wide;
-- other addons' side panels sit at about the same spot.
local SIDE_OFFSET_X, SIDE_OFFSET_Y = 60, 0
local TITLE = ns.GameString("EQUIPMENT_MANAGER", "Equipment Manager")
local EMPTY_TEXT = "No saved sets yet.\n\nSave the gear you're wearing with New Set in the Equipment Manager tab."

local panel = CreateFrame("Frame", "GearSetsForGamepadDocked", UIParent)
panel:SetSize(PADDING + ns.SET_LIST_WIDTH + PADDING, 200)
panel:SetFrameStrata("DIALOG")
panel:SetClampedToScreen(true)
panel:EnableMouse(true)
panel:Hide()
local header = ns.AddDialogChrome(panel, TITLE)

-- FocusNav runs on this layer: shown means the list has the gamepad. Its
-- glow outlines the panel, so you can see which side has the D-pad.
local focus = CreateFrame("Frame", "GearSetsForGamepadDockedFocus", panel)
focus:SetAllPoints(panel)
focus:Hide()

local hint = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
hint:SetPoint("BOTTOM", panel, "BOTTOM", 0, 16)
hint:Hide()

local list, Focus, Release

-- Under the list while it doesn't have the gamepad: how to get back in.
local function UpdateHint()
    if not panel:IsShown() or focus:IsShown() or not Kit.IsGamepadActive() or (list and list.count == 0) then
        hint:Hide()
        return
    end
    local key = GetBindingKey and GetBindingKey(ns.TOGGLE_BINDING)
    if key then
        hint:SetText(Kit.BindingGlyph(key, HINT_GLYPH_SIZE, GetBindingText and GetBindingText(key) or key)
            .. " Choose a Set")
    else
        hint:SetText("Bind Show Gear Sets in Options to choose here")
    end
    hint:Show()
end
ns.UpdateDockedHint = UpdateHint
ns.dockedHint = hint

list = ns.CreateSetList({
    parent = panel,
    navWindow = focus,
    titlePlate = header,
    emptyText = EMPTY_TEXT,
    -- B hands the gamepad back to the Character window.
    backLabel = ns.GameString("BACK", "Back"),
    onClose = function() Release() end,
    onLeft = function() Release() end,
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
list.scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", PADDING, -TOP)

-- Sized to the sets (all 10 fit on screen), the buttons and the hint line.
local function Layout()
    local listHeight = list:Height()
    list.scroll:SetHeight(list.count > 0 and list.content:GetHeight() or listHeight)
    panel:SetHeight(TOP + listHeight + HINT_HEIGHT + PADDING)
    list:UpdateScroll()
end

-- Gives the list the gamepad (out of combat, with sets to choose from).
Focus = function(startItem)
    if InCombatLockdown() or not panel:IsShown() or not Kit.IsGamepadActive() or list.count == 0 then
        return false
    end
    if not focus:IsShown() then
        list.nav:SetStartItem(list:ItemShown(startItem) and startItem or list:StartItem())
        focus:Show()
    end
    UpdateHint()
    return true
end

-- Hands the gamepad back to the Character window.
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

local function ShouldDock()
    if not ns.DB().dockInCharacter then return false end
    local pane = Pane()
    if not (pane ~= nil and pane:IsVisible() and GamepadUIOn()) then return false end
    -- Blizzard's New Set / Edit popup opens beside the window too: step aside.
    local popup = rawget(_G, "GearManagerPopupFrame")
    return not (popup and popup:IsShown())
end

local function Dock()
    local character = rawget(_G, "CharacterFrame") or Pane()
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", character, "TOPRIGHT", SIDE_OFFSET_X, SIDE_OFFSET_Y)
    list:Populate(true)
    Layout()
    panel:Show()
    -- One list at a time.
    if ns.window and ns.window:IsShown() then ns.window:Hide() end
    if not Focus() then UpdateHint() end
end

local function Undock()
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
    return string.format("Equipment Manager tab: %s, gamepad UI: %s, tab %s, Blizzard's list %s, our panel %s",
        pane and (visible and "open" or "closed") or "not found", GamepadUIOn() and "on" or "off",
        Size(pane), Size(pane and pane.ScrollBox), Size(panel))
end

-- Turning the option off undocks at once (the watcher would within 0.1 s).
function ns.ApplyDockSetting()
    if not ns.DB().dockInCharacter and panel:IsShown() then Undock() end
end
