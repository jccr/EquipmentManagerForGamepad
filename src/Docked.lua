local _, ns = ...

-- ---------------------------------------------------------------------------
-- The set list on the Character window's Equipment Manager tab
-- ---------------------------------------------------------------------------
-- With the gamepad UI on, Blizzard's own list in that tab stays empty (its
-- ScrollBox measured 0x352 in game, 2026-12-05: gamepad mode re-anchors it
-- with one point and a height, PaperDollEquipmentManagerPaneMixin:
-- InitializeGamepad). This covers that empty list with ours, from the moment
-- the tab opens until it closes. It covers Blizzard's New Set button too
-- (and the gamepad cursor's chevron on it: our DIALOG panel draws over it,
-- seen in game 2026-12-07): our list ends with its own New Set card, which
-- presses Blizzard's, right after the sets. Blizzard's cursor can still
-- land on the covered button; when it does, the list takes the gamepad, on
-- that card.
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
--   - Y (the Equipment Manager prompt under the right side) or a click on
--     a set brings focus back.
local Kit = ns.GamepadKit
-- Blizzard's tab (PaperDollFrame.xml, EquipmentManagerPane, 233x404 in
-- game): the panel fills it, over New Set (34 tall at 50 above the bottom).
-- The pane's border is about 4 wide; the list sits inside. The bottom stops
-- 4 short of the pane's: flush, it covered the top of the Character
-- window's bottom border (seen in game, 2026-12-07).
local BOTTOM_CLEARANCE = 4
-- Room under the cards, matching the room above them.
local LIST_BOTTOM = 16
local INSET = 4
local LIST_TOP = 16
local LIST_WIDTH = 225
local EMPTY_TEXT = "No saved sets yet.\n\nSave the gear you're wearing with New Set below."

local panel = CreateFrame("Frame", "EquipmentManagerForGamepadDocked", UIParent)
panel:SetSize(233, 316)
panel:SetFrameStrata("DIALOG")
panel:EnableMouse(true)
panel:Hide()
-- The look of Blizzard's gamepad dropdown menus: their dark rounded
-- background (MenuStyle1Mixin, Blizzard_Menu/Mainline/MenuTemplates.lua),
-- and, while the list has the gamepad, the glow the gamepad UI puts behind a
-- focused menu (FrameGlowTable.MenuProxyTemplate,
-- Blizzard_SharedXMLBase/FocusEffects.lua). The background also covers
-- Blizzard's empty list and anything under the tab, like a bank window.
local BACKGROUND_ATLAS = "common-dropdown-bg"
local GLOW_ATLAS = "gamepad-menuproxy-focus-prototype"
-- The dropdown background is see-through in places: Blizzard's covered New
-- Set button showed through it (seen in game, 2026-12-07). A solid layer
-- underneath hides what's under the panel.
local solid = panel:CreateTexture(nil, "BACKGROUND", nil, -8)
solid:SetPoint("TOPLEFT", INSET, -INSET)
solid:SetPoint("BOTTOMRIGHT", -INSET, 0)
solid:SetColorTexture(0, 0, 0, 1)
local background = panel:CreateTexture(nil, "BACKGROUND", nil, -7)
background:SetPoint("TOPLEFT", INSET, -INSET)
background:SetPoint("BOTTOMRIGHT", -INSET, 0)
if not (Kit.AtlasExists(BACKGROUND_ATLAS) and background:SetAtlas(BACKGROUND_ATLAS) ~= false) then
    background:SetColorTexture(0.03, 0.03, 0.03, 0.96)
end

-- Drawn the way Blizzard draws it (FrameGlowTemplate, FocusEffectTemplates
-- .xml): a texture filling a frame, so the atlas's built-in nine-slice edges
-- keep their shape; tinted with the player's Focus Glow Color and Opacity
-- (Gamepad options). Blizzard draws it at half scale, 8 out and 10 up from
-- the background (7 out and 4 down at the bottom right). That came out faint
-- next to the Character window's own glow (2026-12-06), so additive copies
-- over it make it brighter. Drawing it at full scale for thickness bent its
-- corners into chamfers and pulled its line off the background's edge (seen
-- in game, 2026-12-06): the half scale stays.
local GLOW_SCALE = 0.5
local GLOW_COLORS = { { 1, 0.9, 0.4 }, { 0, 0, 0 }, { 0.3, 0.5, 1 } }
local hasGlow = Kit.AtlasExists(GLOW_ATLAS)

local function CVarNumber(name)
    local get = (C_CVar and C_CVar.GetCVar) or GetCVar
    return get and tonumber(get(name))
end

-- Around a menu background; hidden until glow:ShowGlow(). The More menu
-- (MoreMenu.lua) has one too. Returns the glow and its textures.
function ns.CreateMenuGlow(parent, name, around)
    local frame = CreateFrame("Frame", name, parent)
    frame:SetScale(GLOW_SCALE)
    frame:SetPoint("TOPLEFT", around, "TOPLEFT", -8 / GLOW_SCALE, 10 / GLOW_SCALE)
    frame:SetPoint("BOTTOMRIGHT", around, "BOTTOMRIGHT", 7 / GLOW_SCALE, -4 / GLOW_SCALE)
    local textures = {}
    for sublevel, blend in ipairs({ "BLEND", "ADD", "ADD" }) do
        local texture = frame:CreateTexture(nil, "BACKGROUND", nil, sublevel)
        texture:SetAllPoints()
        if hasGlow then texture:SetAtlas(GLOW_ATLAS) end
        texture:SetBlendMode(blend)
        textures[sublevel] = texture
    end
    frame:Hide()
    function frame:ShowGlow()
        if not hasGlow then return end
        local color = GLOW_COLORS[CVarNumber("GamepadFocusStateColor") or 1]
        if color then
            for _, texture in ipairs(textures) do texture:SetVertexColor(color[1], color[2], color[3]) end
        end
        self:SetAlpha(CVarNumber("GamepadFocusStateOpacity") or 1)
        self:Show()
    end
    return frame, textures
end
local glow, glowTextures = ns.CreateMenuGlow(panel, "EquipmentManagerForGamepadDockedGlow", background)

-- FocusNav runs on this layer: shown means the list has the gamepad, and
-- the glow shows so you can see which side has the D-pad.
local focus = CreateFrame("Frame", "EquipmentManagerForGamepadDockedFocus", panel)
focus:SetAllPoints(panel)
focus:Hide()
focus:SetScript("OnShow", function() glow:ShowGlow() end)
focus:SetScript("OnHide", function() glow:Hide() end)

local list, Focus, Release
-- Set while something the list opened (the More menu, a Yes/No dialog, the
-- name and icon window) has the gamepad: the list takes it back
-- when that's gone.
local resumeList = false
local function ResumeList()
    if not resumeList then return end
    if InCombatLockdown() or not panel:IsShown() then
        resumeList = false
    elseif Focus(list.selected) then
        resumeList = false
    end
end
-- Lets go of the gamepad for open(closed), which returns false if it couldn't.
local function LendGamepad(open)
    focus:Hide()
    resumeList = true
    local opened = open(function(resume)
        resumeList = resume
        ResumeList()
    end)
    if not opened then ResumeList() end
end

-- X Bind closes the Character window first. While it's open its gamepad
-- navigation keeps LB/RB (its tabs) and the D-pad, so Blizzard's bar paging
-- (LB+RB with D-pad Left/Right) never reached the bars behind the prompt
-- (2026-12-06). Closing it from addon code would taint its gamepad layer,
-- so X goes to a secure button that clicks Blizzard's own close button (run
-- by the game, untainted, as for a key press); the prompt opens afterwards,
-- from PostClick, once the window is gone.
local closeAndBind = CreateFrame("Button", "EquipmentManagerForGamepadCloseAndBind", UIParent,
    "SecureActionButtonTemplate")
closeAndBind:RegisterForClicks("AnyDown", "AnyUp")
closeAndBind:SetAttribute("type", "click")
local bindPending

local function CloseButton()
    local frame = rawget(_G, "CharacterFrame")
    return frame and frame:IsShown() and rawget(_G, "CharacterFrameCloseButton") or nil
end

-- The "+ New Set" card: A goes to this secure button, which clicks
-- Blizzard's own New Set button (PaperDollEquipmentManagerPaneNewSet_OnClick
-- opens the popup and ignores shirt and tabard), run by the game untainted.
-- Blizzard's sits at the bottom of the pane, a long way from the sets.
local newSet = CreateFrame("Button", "EquipmentManagerForGamepadNewSet", UIParent, "SecureActionButtonTemplate")
newSet:RegisterForClicks("AnyDown")
newSet:SetAttribute("type", "click")

-- Y asks before saving with Blizzard's own dialog. Its Save button works on
-- the set selected in its own list, so this takes two of its buttons:
-- pressing Y clicks the set there, letting go clicks Save, which shows the
-- dialog. (A secure button makes one click per press or release; PreClick
-- turns on both.) Blizzard turns its Save off for the set you're wearing, so
-- it's turned on for that one click: that only redraws the button (its
-- OnEnable, ThreeSliceButtonTemplate), and its OnClick doesn't check. When no
-- dialog shows (Blizzard's list may have no button for the last sets), ours
-- asks instead.
local saveSet = CreateFrame("Button", "EquipmentManagerForGamepadSave", UIParent, "SecureActionButtonTemplate")
saveSet:RegisterForClicks("AnyDown", "AnyUp")
saveSet:SetAttribute("type", "click")

local NewSetHasCursor
-- Up from the first set, Down from New Set: hand the gamepad back, unless
-- Blizzard's cursor is on its covered New Set (false: the list wraps).
local function LeaveUnlessHidden()
    local read, on = pcall(NewSetHasCursor)
    if read and on then return false end
    Release(true)
end

list = ns.CreateSetList({
    parent = panel,
    navWindow = focus,
    emptyText = EMPTY_TEXT,
    width = LIST_WIDTH,
    -- B hands the gamepad back to the Character window.
    backLabel = ns.GameString("BACK", "Back"),
    onClose = function() Release(true) end,
    onLeft = function() Release(true) end,
    -- Left, Up from the first set and Down from the last hand the gamepad
    -- back (see Release). Right stays on the set.
    -- With Blizzard's cursor on its covered New Set (where you couldn't see
    -- it), these wrap around the list instead: we keep the gamepad.
    onDownFromLast = function() return LeaveUnlessHidden() end,
    onUpFromFirst = function() return LeaveUnlessHidden() end,
    -- Clicking a set gives the list the gamepad, on that set.
    onRowClick = function(index)
        ns.CloseMoreMenu()
        Focus(index)
    end,
    newSetButton = newSet:GetName(),
    -- X: close the Character window, then bind (see closeAndBind).
    -- Y on a set: Blizzard's Save (see saveSet).
    keyTargets = function(item)
        if not list or not item or item == list.items[list.newItem] then return nil end
        local targets = { PAD4 = saveSet:GetName() }
        if list.canBind and CloseButton() then targets.PAD3 = closeAndBind:GetName() end
        return targets
    end,
    -- The More menu takes the gamepad until it, and what it opened, close.
    onMore = function(set, card)
        LendGamepad(function(closed) return ns.OpenMoreMenu(set, card, closed) end)
    end,
    -- So does the question before a save.
    onConfirm = function(text, onYes)
        LendGamepad(function(closed) return ns.OpenConfirm(text, onYes, closed) end)
    end,
    -- The bind prompt takes the gamepad while it's up; the list gets it
    -- back on the same set if the tab is still open.
    onBind = function(set)
        focus:Hide()
        local function Resume()
            if panel:IsShown() then Focus(list.selected) end
        end
        if not ns.BindSet(set, Resume) then Resume() end
    end,
})
ns.dockedList = list

-- The close button is Blizzard's; it's set (out of combat) when X is armed.
closeAndBind:SetScript("PreClick", function()
    local row = list.rows[list.nav.index]
    bindPending = row and row.set or nil
    if not InCombatLockdown() then closeAndBind:SetAttribute("clickbutton", CloseButton()) end
end)
-- Runs for the press and the release; the action happens on one of them
-- (Blizzard's ActionButtonUseKeyDown). The prompt opens once the window is
-- closed.
closeAndBind:SetScript("PostClick", function()
    local frame = rawget(_G, "CharacterFrame")
    if not bindPending or (frame and frame:IsShown()) then return end
    local set = bindPending
    bindPending = nil
    focus:Hide()
    ns.BindSet(set)
end)
-- GamepadKit's own glow (the Game Menu's, sized for a dialog border) gives
-- way to the menu glow above; it stays in place, just unseen.
if list.nav.glow then list.nav.glow:SetAlpha(0) end
list.scroll:SetPoint("TOP", panel, "TOP", 0, -LIST_TOP)

-- The cards scroll when they don't all fit.
local function Layout()
    local room = panel:GetHeight() - LIST_TOP - LIST_BOTTOM
    list.scroll:SetHeight(math.max(ns.ROW_PITCH, math.min(list:Height(), room)))
    list:UpdateScroll()
end

-- Blizzard's New Set / Edit popup (GearManagerPopupFrame) opens beside the
-- Character window: the list stays on screen, but lets go of the gamepad
-- while it's open.
local function PopupOpen()
    local popup = rawget(_G, "GearManagerPopupFrame")
    return popup ~= nil and popup:IsShown()
end

-- Gives the list the gamepad (out of combat, with sets to choose from).
Focus = function(startItem)
    if InCombatLockdown() or not panel:IsShown() or not Kit.IsGamepadActive() or not list:HasItems()
        or PopupOpen() or ns.MoreMenuBusy() then
        return false
    end
    if not focus:IsShown() then
        list.nav:SetStartItem(list:ItemShown(startItem) and startItem or list:StartItem())
        focus:Show()
    end
    return true
end

-- Hands the gamepad back to the Character window: Blizzard's own cursor
-- takes over, where it last was (Down past the last set does this too, but
-- the cursor doesn't land on New Set: seen in game, 2026-12-05). Our chevron
-- can't go to New Set itself: pressing it from addon code would open
-- Blizzard's popup tainted, and its gamepad layer with it. Moving Blizzard's
-- cursor (SmartNavigation:SelectButton) from addon code would taint it too.
-- byYou: you left the list (B, Left, Down past the end), rather
-- than the popup or an empty list taking it. If Blizzard's cursor is then on
-- its covered New Set button, the list leaves it there (see the watcher).
local leftOnNewSet = false
Release = function(byYou)
    if byYou and focus:IsShown() then
        local read, on = pcall(NewSetHasCursor)
        leftOnNewSet = read and on or false
    end
    focus:Hide()
end

-- ---------------------------------------------------------------------------
-- Following the Character window
-- ---------------------------------------------------------------------------
local function Pane()
    local paperDoll = rawget(_G, "PaperDollFrame")
    return paperDoll and paperDoll.EquipmentManagerPane
end

-- Blizzard's New Set button, set (out of combat) before each press.
newSet:SetScript("PreClick", function(self)
    if InCombatLockdown() then return end
    local pane = Pane()
    self:SetAttribute("clickbutton", pane and pane.NewSet or nil)
end)

local savePending, turnedOn
local function StillOnPendingSet()
    local selected = list:SelectedSet()
    return savePending ~= nil and selected ~= nil and selected.id == savePending.id and focus:IsShown()
end
saveSet:SetScript("PreClick", function(self, _, down)
    if InCombatLockdown() then return end
    local pane, target = Pane(), nil
    if down then
        savePending = list:SelectedSet()
        target = savePending and ns.BlizzardSetButton(savePending.id)
    elseif StillOnPendingSet() and pane and ns.Readable(pane.selectedSetID) == savePending.id then
        -- Only when the press did select this set there: Save must never ask
        -- about another one.
        target = pane.SaveSet
        if target and not target:IsEnabled() then
            target:Enable()
            turnedOn = target
        end
    end
    self:SetAttribute("useOnKeyDown", down and true or false)
    self:SetAttribute("clickbutton", target)
end)
saveSet:SetScript("PostClick", function(_, _, down)
    if turnedOn then
        turnedOn:Disable()
        turnedOn = nil
    end
    if down then return end
    local still = StillOnPendingSet()
    savePending = nil
    if ns.GameDialogShown() then
        -- The watcher gives the gamepad back once it's answered.
        LendGamepad(function() return true end)
    elseif still then
        list:Save()
    end
    -- Else: moved to another set, or left the list, with Y held.
end)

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
-- Blizzard's cursor on its covered New Set button
-- ---------------------------------------------------------------------------
-- We only read where its cursor is (SmartNavigation:GetCurrentButton,
-- Blizzard_GamepadSmartNavigation); nothing of it is hooked or changed.
NewSetHasCursor = function()
    local nav, pane = rawget(_G, "SmartNavigation"), Pane()
    if not (nav and nav.GetCurrentButton and pane and pane.NewSet) then return false end
    local ok, button = pcall(nav.GetCurrentButton, nav)
    return ok and ns.Readable(button) == pane.NewSet
end

-- Blizzard's cursor chevron on the covered New Set shows through our panel:
-- it's drawn in TOOLTIP strata (SmartNavigation), above our DIALOG panel
-- (seen in game, 2026-12-07). A patch of our own in TOOLTIP strata, just
-- above it, hides it: placed every frame over where it is (its texture's
-- rect, read only, plus its 4-pixel bob), shown only while the cursor is
-- on the covered button. The patch redraws what's under it, cut to its
-- size (it clips its children): the panel's background (its art, border
-- line and all, at full size), and a copy of our glow on top, so the glow's line runs on unbroken (a plain black patch
-- cut the line: seen in game, 2026-12-07). It reaches no further than the
-- glow's outer edge. Our own chevron is raised above the patch.
local BOB = 5
local chevronPatch = CreateFrame("Frame", nil, panel)
chevronPatch:SetFrameStrata("TOOLTIP")
chevronPatch:SetClipsChildren(true)
chevronPatch:Hide()
local patchFill = CreateFrame("Frame", nil, chevronPatch)
patchFill:SetAllPoints(background)
local patchFillTexture = patchFill:CreateTexture(nil, "BACKGROUND", nil, -8)
patchFillTexture:SetAllPoints()
patchFillTexture:SetColorTexture(0, 0, 0, 1)
-- The background's own art at its full size (its thin border line too: a
-- plain black patch cut it while the list didn't have the gamepad, seen in
-- game 2026-12-07).
local patchBackground = patchFill:CreateTexture(nil, "BACKGROUND", nil, -7)
patchBackground:SetAllPoints()
if not (Kit.AtlasExists(BACKGROUND_ATLAS) and patchBackground:SetAtlas(BACKGROUND_ATLAS) ~= false) then
    patchBackground:SetColorTexture(0.03, 0.03, 0.03, 0.96)
end
local glowCopy = CreateFrame("Frame", nil, chevronPatch)
glowCopy:SetScale(GLOW_SCALE)
glowCopy:SetPoint("TOPLEFT", background, "TOPLEFT", -8 / GLOW_SCALE, 10 / GLOW_SCALE)
glowCopy:SetPoint("BOTTOMRIGHT", background, "BOTTOMRIGHT", 7 / GLOW_SCALE, -4 / GLOW_SCALE)
local glowCopyTextures = {}
for sublevel, blend in ipairs({ "BLEND", "ADD", "ADD" }) do
    local texture = glowCopy:CreateTexture(nil, "BACKGROUND", nil, sublevel)
    texture:SetAllPoints()
    if hasGlow then texture:SetAtlas(GLOW_ATLAS) end
    texture:SetBlendMode(blend)
    glowCopyTextures[sublevel] = texture
end

-- Each copy draws the way its original does: the same pixel snapping (the
-- copy's border line came out fainter than the original's: seen in game,
-- 2026-12-07; a 1-pixel line drawn between pixels spreads over two).
local function MatchSnapping(copy, original)
    if original.IsSnappingToPixelGrid and copy.SetSnapToPixelGrid then
        copy:SetSnapToPixelGrid(original:IsSnappingToPixelGrid())
    end
    if original.GetTexelSnappingBias and copy.SetTexelSnappingBias then
        copy:SetTexelSnappingBias(original:GetTexelSnappingBias())
    end
end
MatchSnapping(patchFillTexture, solid)
MatchSnapping(patchBackground, background)
for i, texture in ipairs(glowCopyTextures) do MatchSnapping(texture, glowTextures[i]) end

-- Our cards under the patch: copies of their textures (a set's icon and its
-- frame, the New Set card's plus), cut to the patch and to the list's
-- scrolling area (the patch hid the left of a set's icon: seen in game,
-- 2026-12-07). Text and the card art start right of the chevron's reach.
local patchList = CreateFrame("Frame", nil, chevronPatch)
patchList:SetClipsChildren(true)
local cardCopies = {}

-- UIParent coordinates of a region, or nil.
local function UIRect(region)
    local left, right, top, bottom = region:GetLeft(), region:GetRight(), region:GetTop(), region:GetBottom()
    if not (left and right and top and bottom) then return nil end
    local toUI = region:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return left * toUI, right * toUI, top * toUI, bottom * toUI
end

ns.UIRect = UIRect

local function CopyTexture(copy, original)
    local atlas = original.GetAtlas and original:GetAtlas()
    if atlas then
        copy:SetAtlas(atlas)
    else
        copy:SetTexture(original:GetTexture())
        copy:SetTexCoord(original:GetTexCoord())
    end
    copy:SetVertexColor(original:GetVertexColor())
    copy:SetAlpha(original:GetAlpha())
    copy:SetBlendMode(original:GetBlendMode())
    copy:SetDrawLayer(original:GetDrawLayer())
    copy:ClearAllPoints()
    copy:SetAllPoints(original)
    MatchSnapping(copy, original)
    copy:Show()
end

-- Copies the shown textures of our cards that reach into the patch's rect.
local function CopyCards(left, right, top, bottom)
    patchList:ClearAllPoints()
    patchList:SetAllPoints(list.scroll)
    local used = 0
    local cards = {}
    for _, row in ipairs(list.rows) do if row:IsVisible() then cards[#cards + 1] = row end end
    if list.newRow and list.newRow:IsVisible() then cards[#cards + 1] = list.newRow end
    for _, card in ipairs(cards) do
        for _, region in ipairs({ card:GetRegions() }) do
            if region:IsObjectType("Texture") and region:IsVisible() then
                local l, r, t, b = UIRect(region)
                if l and l < right and r > left and b < top and t > bottom then
                    used = used + 1
                    local copy = cardCopies[used]
                    if not copy then
                        copy = patchList:CreateTexture()
                        cardCopies[used] = copy
                    end
                    CopyTexture(copy, region)
                end
            end
        end
    end
    for i = used + 1, #cardCopies do cardCopies[i]:Hide() end
end

-- One physical screen pixel, in UIParent units.
local function PixelSize()
    local _, height = GetPhysicalScreenSize()
    if not height or height <= 0 then return nil end
    return 768 / height / UIParent:GetEffectiveScale()
end

-- The copy shows as the glow does, in its color.
local function SyncGlowCopy()
    glowCopy:SetShown(glow:IsShown())
    glowCopy:SetAlpha(glow:GetAlpha())
    for i, texture in ipairs(glowTextures) do
        if texture.GetVertexColor then glowCopyTextures[i]:SetVertexColor(texture:GetVertexColor()) end
    end
end

-- Where Blizzard's chevron is drawn, in UIParent coordinates, or nil.
local function BlizzardChevronRect()
    local nav = rawget(_G, "SmartNavigation")
    local pointer = nav and nav.Pointer
    local icon = pointer and pointer.Icon
    local art = icon and icon.Cursor
    if not (art and art:IsVisible()) then return nil end
    local left, right, top, bottom = art:GetLeft(), art:GetRight(), art:GetTop(), art:GetBottom()
    if not (left and right and top and bottom) then return nil end
    local scale = art:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return left * scale, right * scale, top * scale, bottom * scale, icon:GetFrameLevel()
end

local function UpdateChevronPatch()
    local read, onNewSet = pcall(NewSetHasCursor)
    local ok, left, right, top, bottom, level
    if read and onNewSet and panel:IsShown() then ok, left, right, top, bottom, level = pcall(BlizzardChevronRect) end
    if not (ok and left) then
        chevronPatch:Hide()
        return
    end
    -- Its bob, then no further than the glow's outer edge.
    left, right = left - BOB, right + BOB
    local edge = glow
    local eLeft, eRight, eTop, eBottom = edge:GetLeft(), edge:GetRight(), edge:GetTop(), edge:GetBottom()
    if eLeft and eRight and eTop and eBottom then
        local toUI = edge:GetEffectiveScale() / UIParent:GetEffectiveScale()
        left, right = math.max(left, eLeft * toUI), math.min(right, eRight * toUI)
        top, bottom = math.min(top, eTop * toUI), math.max(bottom, eBottom * toUI)
    end
    -- Its edges on whole screen pixels, so it cuts between pixels, never
    -- through one.
    local pixel = PixelSize()
    if pixel then
        left, right = math.floor(left / pixel) * pixel, math.ceil(right / pixel) * pixel
        bottom, top = math.floor(bottom / pixel) * pixel, math.ceil(top / pixel) * pixel
    end
    if right <= left or top <= bottom then
        chevronPatch:Hide()
        return
    end
    local scale = chevronPatch:GetEffectiveScale() / UIParent:GetEffectiveScale()
    chevronPatch:ClearAllPoints()
    chevronPatch:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left / scale, top / scale)
    chevronPatch:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMLEFT", right / scale, bottom / scale)
    local base = math.min(9990, (level or 0) + 5)
    chevronPatch:SetFrameLevel(base)
    patchFill:SetFrameLevel(base + 1)
    glowCopy:SetFrameLevel(base + 2)
    patchList:SetFrameLevel(base + 3)
    SyncGlowCopy()
    CopyCards(left, right, top, bottom)
    local ours = list.nav.chevron
    if ours and ours:GetFrameLevel() <= base + 3 then ours:SetFrameLevel(base + 5) end
    chevronPatch:Show()
end
-- The mouse on our New Set card: the secure New Set button (the one A
-- clicks) is laid over the card, so a click runs Blizzard's New Set
-- untainted. It's placed in screen coordinates, never anchored to the card:
-- a protected frame anchored to ours would make our panel protected in
-- combat. Placed only out of combat, cut to the list's visible area; taken
-- off as combat starts (PLAYER_REGEN_DISABLED comes before the lockdown).
newSet:SetFrameStrata("DIALOG")
newSet:SetScript("OnEnter", function() if list.newRow then list.newRow.hoverArt:Show() end end)
newSet:SetScript("OnLeave", function() if list.newRow then list.newRow.hoverArt:Hide() end end)
local newSetPlaced = false
local function TakeNewSetOff()
    if not newSetPlaced or InCombatLockdown() then return end
    newSetPlaced = false
    newSet:ClearAllPoints()
    if list.newRow then list.newRow.hoverArt:Hide() end
end
local function PlaceNewSet()
    local card = list.newRow
    if InCombatLockdown() then return end
    if not (card and panel:IsShown() and card:IsVisible()) then
        TakeNewSetOff()
        return
    end
    local left, right, top, bottom = UIRect(card)
    local sl, sr, st, sb = UIRect(list.scroll)
    if left and sl then
        left, right = math.max(left, sl), math.min(right, sr)
        top, bottom = math.min(top, st), math.max(bottom, sb)
    end
    if not left or right <= left or top <= bottom then
        TakeNewSetOff()
        return
    end
    local scale = newSet:GetEffectiveScale() / UIParent:GetEffectiveScale()
    newSet:ClearAllPoints()
    newSet:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left / scale, top / scale)
    newSet:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMLEFT", right / scale, bottom / scale)
    newSet:SetFrameLevel(card:GetFrameLevel() + 5)
    newSetPlaced = true
end
newSet:RegisterEvent("PLAYER_REGEN_DISABLED")
newSet:SetScript("OnEvent", TakeNewSetOff)

panel:SetScript("OnUpdate", function()
    pcall(PlaceNewSet)
    local ok, err = pcall(UpdateChevronPatch)
    if not ok then
        ns.lastError = tostring(err)
        chevronPatch:Hide()
    end
end)
panel:HookScript("OnHide", function()
    chevronPatch:Hide()
    TakeNewSetOff()
end)
ns.dockedChevronPatch = chevronPatch
ns.dockedBackground = background



-- ---------------------------------------------------------------------------
-- Y: Equipment Manager, from anywhere on the Character window's right side
-- ---------------------------------------------------------------------------
-- While Blizzard's cursor is on the right side (Stats, Titles or the
-- Equipment Manager tab) and the list doesn't have the gamepad, Y is ours,
-- shown as a prompt under that side. Blizzard's right side prompts only A and
-- B (PaperDollEquipmentManagerPaneMixin:CreateGamepadPromptedBindings), so Y
-- is free there.
--   - On another tab, Y clicks Blizzard's Equipment Manager tab button
--     through an override binding: the game presses it as for a key, so
--     Blizzard's own OnClick runs untainted. Addon code calling it would
--     taint the sidebar and its gamepad layer. The tab opening then docks
--     the list, which takes the gamepad.
--   - On the Equipment Manager tab, Y gives the list the gamepad.
-- Everything else is read only: where Blizzard's focus is
-- (CharacterFrame.currentFrameFocus, its right footer) and which frame
-- SmartNavigation drives (a menu opened from A takes it over).
local FRAME_FOCUS_RIGHT = 2
local EQUIPMENT_TAB = "PaperDollSidebarTab2"
local SHORTCUT_GLYPH_SIZE = 34
local SHORTCUT_LABEL = "Equipment Manager"

local shortcut = CreateFrame("Button", "EquipmentManagerForGamepadShortcut", UIParent)
shortcut:SetFrameStrata("DIALOG")
shortcut:SetHeight(44)
shortcut:Hide()
local shortcutBg = shortcut:CreateTexture(nil, "BACKGROUND")
shortcutBg:SetAllPoints()
local shortcutBorder = shortcut:CreateTexture(nil, "BORDER")
shortcutBorder:SetAllPoints()
if Kit.AtlasExists("gamepad-footer-slot-bg") then
    shortcutBg:SetAtlas("gamepad-footer-slot-bg")
    shortcutBorder:SetAtlas("gamepad-footer-slot-frameneutral")
else
    shortcutBg:SetColorTexture(0, 0, 0, 0.8)
end
local shortcutText = shortcut:CreateFontString(nil, "OVERLAY", "GameFontNormal")
shortcutText:SetPoint("CENTER")
-- nil (not ours), "tab" (open the tab) or "focus" (into the list).
local shortcutMode, SetShortcut
shortcut:SetScript("OnClick", function()
    if Focus() then SetShortcut(nil) end
end)
ns.shortcutHint = shortcut

-- Whether Blizzard's cursor sits over the right side. Blizzard only switches
-- its focus (and footer) to the right when the cursor leaves an equipment
-- slot rightward (CharacterFrameMixin:SwapToRightSide); from the button at
-- the top of the left side the cursor reaches the stats with the focus still
-- "left" (seen in game, 2026-12-06), so where the cursor is counts too.
-- That button (CharacterFrame.RightPaneToggleButton, the arrow that shows or
-- hides the right side) counts as well: the cursor often starts on it when
-- the Character window opens, so Y shows from the first moment.
local function CursorOverRight(nav)
    local host = rawget(_G, "CharacterFrameRightPaneHost")
    if not (nav and nav.GetCurrentButton and host) then return false end
    local ok, button = pcall(nav.GetCurrentButton, nav)
    button = ok and ns.Readable(button) or nil
    if not (button and button.GetCenter) then return false end
    local frame = rawget(_G, "CharacterFrame")
    if frame and button == frame.RightPaneToggleButton then return true end
    local x = button:GetCenter()
    local left, right = host:GetLeft(), host:GetRight()
    return x ~= nil and left ~= nil and right ~= nil and x >= left and x <= right
end

local function RightSideHasCursor()
    local frame = rawget(_G, "CharacterFrame")
    local paperDoll = rawget(_G, "PaperDollFrame")
    if not (frame and paperDoll and frame:IsShown() and paperDoll:IsVisible()) then return false end
    local nav = rawget(_G, "SmartNavigation")
    local footer = frame.rightFooter
    local legend = footer and footer.inputLegend
    local rightFocus = ns.Readable(frame.currentFrameFocus) == FRAME_FOCUS_RIGHT
        and not (legend and not legend:IsShown())
    if not (rightFocus or CursorOverRight(nav)) then return false end
    if nav and nav.GetActiveFrame then
        local ok, active = pcall(nav.GetActiveFrame, nav)
        if ok and active ~= nil and ns.Readable(active) ~= frame then return false end
    end
    return true
end

local function WantedShortcut()
    if InCombatLockdown() or not GamepadUIOn() then return nil end
    if focus:IsShown() or not RightSideHasCursor() then return nil end
    local popup = rawget(_G, "GearManagerPopupFrame")
    if popup and popup:IsShown() or ns.MoreMenuBusy() then return nil end
    if panel:IsShown() then
        return list:HasItems() and "focus" or nil
    end
    local pane, tab = Pane(), rawget(_G, EQUIPMENT_TAB)
    if pane and pane:IsVisible() then return nil end
    if not (tab and tab:IsVisible() and tab:IsEnabled()) then return nil end
    return "tab"
end

-- Override bindings can't change in combat; entering combat drops it.
SetShortcut = function(mode)
    if mode == shortcutMode or InCombatLockdown() then return end
    shortcutMode = mode
    ClearOverrideBindings(shortcut)
    if mode == "tab" then
        SetOverrideBindingClick(shortcut, true, "PAD4", EQUIPMENT_TAB, "LeftButton")
    elseif mode == "focus" then
        SetOverrideBindingClick(shortcut, true, "PAD4", shortcut:GetName(), "LeftButton")
    end
    if mode then
        shortcutText:SetText(Kit.Prompt("PAD4", SHORTCUT_LABEL, SHORTCUT_GLYPH_SIZE, "Y"))
        shortcut:SetWidth(math.max(160, (shortcutText:GetStringWidth() or 0) + 40))
        local host = rawget(_G, "CharacterFrameRightPaneHost") or Pane()
        shortcut:ClearAllPoints()
        shortcut:SetPoint("TOP", host, "BOTTOM", 0, -10)
        shortcut:Show()
    else
        shortcut:Hide()
    end
end
shortcut:RegisterEvent("PLAYER_REGEN_DISABLED")
shortcut:SetScript("OnEvent", function()
    shortcutMode = nil
    ClearOverrideBindings(shortcut)
    shortcut:Hide()
end)

local function ShouldDock()
    local pane = Pane()
    if not (pane ~= nil and pane:IsVisible() and GamepadUIOn()) then return false end
    return true
end

local function Dock()
    local pane = Pane()
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", pane, "TOPLEFT")
    panel:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, BOTTOM_CLEARANCE)
    -- The legend takes the place of the Character window's own footer, at
    -- its bottom left, and covers it: Blizzard's footer ("A Select") stays
    -- up while the list has the gamepad (seen in game, 2026-12-06). Its
    -- position is read from Blizzard's footer (PromptedBindingFooter: TOPLEFT
    -- at the window's BOTTOMLEFT), never changed.
    list.nav.legend:ClearAllPoints()
    local frame = rawget(_G, "CharacterFrame")
    local footer = frame and frame.leftFooter
    local blizzard = footer and footer.inputLegend
    if blizzard and blizzard.GetLeft and blizzard:GetLeft() then
        list.nav.legend:SetPoint("TOPLEFT", blizzard, "TOPLEFT")
    elseif frame then
        list.nav.legend:SetPoint("TOPLEFT", frame, "BOTTOMLEFT")
    else
        list.nav.legend:SetPoint("TOPRIGHT", pane, "BOTTOMRIGHT", 0, -10)
    end
    list:Populate(true)
    Layout()
    panel:Show()
    Focus()
end

local function Undock()
    resumeList = false
    ns.CloseMoreMenu()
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
    if PopupOpen() and focus:IsShown() then Release() end
    ResumeList()
    -- Blizzard's cursor on its (covered) New Set button, where you can't see
    -- it (after the popup closes, say): the list takes the gamepad on our New
    -- Set button instead. Not when you've just left the list (B, Left) with
    -- the cursor there, until it moves off: your next press moves it.
    local read, onNewSet = pcall(NewSetHasCursor)
    onNewSet = read and onNewSet or false
    if not onNewSet then leftOnNewSet = false end
    if panel:IsShown() and not focus:IsShown() and list:HasItems() and not PopupOpen()
        and not ns.MoreMenuBusy() and onNewSet and not leftOnNewSet and list.newItem then
        Focus(list.newItem)
    end
    local read, mode = pcall(WantedShortcut)
    SetShortcut(read and mode or nil)
end)

-- ---------------------------------------------------------------------------
-- For the rest of the addon
-- ---------------------------------------------------------------------------
function ns.RefreshDocked()
    if not panel:IsShown() then return end
    list:Refresh()
    Layout()
    if not list:HasItems() and focus:IsShown() then Release() end
end
