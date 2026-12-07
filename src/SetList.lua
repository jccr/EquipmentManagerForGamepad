local _, ns = ...

-- ---------------------------------------------------------------------------
-- A list of equipment sets, driven by mouse or gamepad
-- ---------------------------------------------------------------------------
-- Laid out like Blizzard's own Equipment Manager cards: a card per saved set
-- (icon, name, red when items are missing, a tick on the set you're wearing,
-- the selected one highlighted).
--
-- Gamepad: Up/Down move through the cards (the focused card is the selected
-- one), and the face buttons act on it, as Blizzard's gamepad screens do:
-- A Equip, X Bind (while the gamepad action bars show), Y Save, B back. The
-- footer legend shows them. There are no Equip/Save buttons under the cards:
-- reaching them with the D-pad meant passing over other cards. Mouse: click
-- selects, double-click equips (as Blizzard's list does), drag puts the set
-- on an action bar.
--
-- Save overwrites the selected set with what you're wearing, so it asks for
-- a second press instead of Blizzard's confirmation popup: a StaticPopup
-- shown from addon code risks tainting the game's popups and its gamepad
-- layer. The second press has 5 seconds; when they run out the player is
-- told the save was cancelled (moving to another set or closing the list
-- cancels too, quietly). Save is offered on the set you're wearing
-- too: the game can call a set worn when the change doesn't show in its
-- item list (an enchant, a gem), and Blizzard's own Save works then after a
-- flyout change. Equip isn't offered on the worn set.
--
-- Two of these exist: the separate window (Window.lua) and the panel on the
-- Character window's Equipment Manager tab (Docked.lua). Each builds a card for every set
-- the game allows (MAX_EQUIPMENT_SETS_PER_PLAYER, 10 on this client) at load,
-- so its navigation items never change; only which show, and where each
-- D-pad direction leads, so focus never lands on a hidden one.
--
-- local list = ns.CreateSetList({
--     parent = frame,         -- holds the list (position list.scroll in it)
--     navWindow = frame,      -- GamepadKit FocusNav runs while it's shown
--     titlePlate = frame,     -- optional, for FocusNav's title glow
--     closeButton = button,   -- optional: a Close item after the cards
--     emptyText = "...",      -- shown when there are no sets
--     width = 225,            -- optional (default ns.SET_LIST_WIDTH)
--     onClose = function(),   -- B (and combat, while focused)
--     backLabel = "Back",     -- optional: B's legend label (default Close)
--     onLeft = function(),    -- optional: D-pad Left from a card
--     onRight = function(),   -- optional: D-pad Right from a card
--     onUpFromFirst = function(), -- optional: D-pad Up from the first card
--                             --   (returning false: the list wraps instead)
--     onRowClick = function(index), -- optional: a card clicked with the mouse
--     onDownFromLast = function(), -- optional: D-pad Down from the last card
--                             --   (else it wraps to the first, or Close)
--     onEquipped = function(set),
--     onBind = function(set), -- the host opens the prompt (see ns.BindSet)
--     newSetButton = "Name",  -- optional: a "+ New Set" card after the sets;
--                             --   A on it clicks this (secure) button
-- })
-- list:Populate(fresh) -> count   list:Refresh()   list:StartItem()   list:Height()
-- list.nav, list.scroll, list.sets, list.selected
local Kit = ns.GamepadKit

local MAX_SETS = tonumber(rawget(_G, "MAX_EQUIPMENT_SETS_PER_PLAYER")) or 10
ns.MAX_SETS = MAX_SETS
-- Blizzard's GearSetButtonTemplate (Blizzard_UIPanels_Game/Camelot/PaperDollFrame.xml):
-- a 169x44 button whose 152x49 card starts 42 in, the icon 36 at 4, the name
-- 98 wide at 55. Blizzard's tick sits 23 in from the button's right, but
-- its list stretches the button wider than 169; with a 169 row that put the
-- tick over the name (seen in game, 2026-12-05). Ours sits at the card's own
-- right end instead, and the row is as wide as icon and card together.
local CARD_LEFT, CARD_WIDTH, CARD_HEIGHT = 42, 152, 49
local ROW_WIDTH, ROW_HEIGHT = CARD_LEFT + CARD_WIDTH, 44
local TICK_INSET = 12
local ROW_GAP = 6
ns.ROW_PITCH = ROW_HEIGHT + ROW_GAP
ns.CARD_SPAN = CARD_LEFT + CARD_WIDTH
-- The cards centered, with room for the empty-list text. Blizzard's tab is
-- 233 wide inside its border.
ns.SET_LIST_WIDTH = 225
-- The card hangs 5 below its row.
local BOTTOM_MARGIN = CARD_HEIGHT - ROW_HEIGHT

-- The legend's labels: one word each (the game's "Equip Set" and the like
-- repeat what the list already says).
local EQUIP_LABEL = ns.GameString("EQUIPSET_EQUIP", "Equip")
local SAVE_LABEL = ns.GameString("SAVE", "Save")
local BIND_LABEL = "Bind"

-- Navigation items: the cards, then Close, then the New Set card (its
-- index, list.newItem, depends on whether there's a Close).
local CLOSE_ITEM = MAX_SETS + 1
local NEW_LABEL = ns.GameString("PAPERDOLL_NEWEQUIPMENTSET", "New Set")
local SAVE_CONFIRM_SECONDS = 5
-- Delete: hold View, as Blizzard's gamepad "tap or hold" prompts do for
-- actions that can't be undone ("Hold to Unlearn", revoking an invite: 0.5
-- to 1 s; GamepadSharedUtility.CreateTapOrHoldPromptedBinding).
local DELETE_KEY = "PADBACK"
local DELETE_HOLD_SECONDS = 1
local DELETE_LABEL = "Hold to Delete"
-- The footer legend, as GamepadKit's FocusNav draws it.
local LEGEND_GLYPH_SIZE, LEGEND_SPACER = 34, "      "

function ns.SafeCreateFrame(kind, name, parent, template)
    if template then
        local ok, frame = pcall(CreateFrame, kind, name, parent, template)
        if ok and frame then return frame, true end
    end
    return CreateFrame(kind, name, parent), false
end

-- The Game Menu's border and title plate, like TotemBarForGamepad's guide
-- windows. Back to front: border (+1), FocusNav's window glow (+2) and
-- title glow (+3), title plate (+4). Returns the title plate.
function ns.AddDialogChrome(frame, title)
    local base = frame:GetFrameLevel()
    local border, hasBorder = ns.SafeCreateFrame("Frame", nil, frame, "DialogBorderTemplate")
    border:SetFrameLevel(base + 1)
    if not hasBorder then
        border:SetAllPoints()
        local bg = border:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0, 0, 0, 0.85)
    end
    local header, hasHeader = ns.SafeCreateFrame("Frame", nil, frame, "DialogHeaderTemplate")
    header:SetFrameLevel(base + 4)
    if hasHeader and header.Setup then
        header:Setup(title)
    else
        local text = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        text:SetPoint("TOP", frame, "TOP", 0, -12)
        text:SetText(title)
    end
    return header
end

-- Blizzard's atlas when the client has it, else the fallback color.
local function Art(texture, atlas, useAtlasSize, r, g, b, a)
    if Kit.AtlasExists(atlas) then
        texture:SetAtlas(atlas, useAtlasSize)
        return true
    end
    if r then texture:SetColorTexture(r, g, b, a) end
    return false
end

local function ShowTooltip(row)
    if not (row.set and GameTooltip) then return end
    if GameTooltip_SetDefaultAnchor then
        GameTooltip_SetDefaultAnchor(GameTooltip, row)
    else
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    end
    if not (GameTooltip.SetEquipmentSet and pcall(GameTooltip.SetEquipmentSet, GameTooltip, row.set.id)) then
        GameTooltip:SetText(row.set.name)
    end
    GameTooltip:Show()
end
ns.HideTooltip = function() if GameTooltip then GameTooltip:Hide() end end

local function Play(kit)
    if PlaySound and SOUNDKIT and SOUNDKIT[kit] then PlaySound(SOUNDKIT[kit]) end
end

local List = {}
List.__index = List

function List:SelectedSet()
    local row = self.selected and self.rows[self.selected]
    return row and row.set
end

function List:Equip(set)
    if not set or InCombatLockdown() then return end
    -- The sound Blizzard's list plays when a set is equipped from it.
    Play("IG_CHARACTER_INFO_TAB")
    if ns.EquipSet(set) and self.opts.onEquipped then self.opts.onEquipped(set) end
end

-- First press arms it and says what it will do; a second press on the same
-- set saves. Every press says what happened, failures included.
function List:Save()
    local set = self:SelectedSet()
    if not set then return end
    if InCombatLockdown() then
        ns.Message(ns.GameString("ERR_NOT_IN_COMBAT", "You can't do that while in combat."), true)
        return
    end
    if self.saveArmed ~= set.id then
        self.saveArmed = set.id
        local question = ns.GameString("CONFIRM_SAVE_EQUIPMENT_SET", "Save %s with the gear you're wearing?")
        local ok, text = pcall(string.format, question, set.name)
        ns.Message((ok and text or question) .. " Press " .. Kit.Glyph("PAD4", 20, "Y") .. " again.")
        -- Each arming gets its own token, so an old timer can't cancel a
        -- newer question.
        local token = {}
        self.saveToken = token
        C_Timer.After(SAVE_CONFIRM_SECONDS, function()
            if self.saveToken ~= token or not self.saveArmed then return end
            self:DisarmSave()
            ns.Message("Save cancelled: " .. set.name .. " wasn't changed.")
        end)
        return
    end
    self:DisarmSave()
    if ns.SaveSet(set) then
        Play("IG_CHARACTER_INFO_TAB")
        ns.Message(set.name .. ": " .. ns.GameString("SAVED", "Saved"))
    else
        ns.Message("Couldn't save " .. set.name .. (ns.lastError and (": " .. ns.lastError) or "."), true)
    end
end

function List:DisarmSave()
    if not self.saveArmed then return end
    self.saveArmed, self.saveToken = nil, nil
    -- The legend's "Save?" goes back to "Save".
    if self.nav and self.nav.active then self.nav:Update() end
end

-- Holding View on a card: the ring on its footer prompt fills, and the set
-- goes when it's full. Letting go, moving, or combat cancels.
function List:BeginDelete()
    local set = self:SelectedSet()
    if not set then return end
    if InCombatLockdown() then
        ns.Message(ns.GameString("ERR_NOT_IN_COMBAT", "You can't do that while in combat."), true)
        return
    end
    local token = {}
    self.deleteToken = token
    if self.holdRing then self.holdRing:Begin(DELETE_HOLD_SECONDS) end
    C_Timer.After(DELETE_HOLD_SECONDS, function()
        if self.deleteToken ~= token then return end
        self:CancelDelete()
        if ns.DeleteSet(set) then
            ns.Message(set.name .. " deleted.")
        else
            ns.Message("Couldn't delete " .. set.name .. (ns.lastError and (": " .. ns.lastError) or "."), true)
        end
    end)
end

function List:CancelDelete()
    self.deleteToken = nil
    if self.holdRing then self.holdRing:End() end
end

function List:Select(index)
    if self.selected ~= index then
        self:DisarmSave()
        self:CancelDelete()
    end
    self.selected = index
    self:ShowSelection()
end

-- The lit card: the New Set card while the chevron is on it (the selected
-- set stays selected underneath), else the selected set.
function List:ShowSelection()
    local onNew = self.newRow ~= nil and self.nav ~= nil and self.nav.active and self.nav.index == self.newItem
    for i, row in ipairs(self.rows) do row.selectedArt:SetShown(not onNew and i == self.selected) end
    if self.newRow then self.newRow.selectedArt:SetShown(onNew and true or false) end
end

function List:CreateRow(index)
    local content = self.content
    local row = CreateFrame("Button", nil, content)
    row.index = index
    row:SetSize(ROW_WIDTH, ROW_HEIGHT)
    local cardsLeft = math.max(0, math.floor((self.width - ns.CARD_SPAN) / 2))
    row:SetPoint("TOPLEFT", content, "TOPLEFT", cardsLeft, -(index - 1) * ns.ROW_PITCH)

    local function Card(layer, atlas, r, g, b, a)
        local texture = row:CreateTexture(nil, layer)
        texture:SetSize(CARD_WIDTH, CARD_HEIGHT)
        texture:SetPoint("TOPLEFT", row, "TOPLEFT", CARD_LEFT, 0)
        Art(texture, atlas, false, r, g, b, a)
        return texture
    end
    -- All three in BACKGROUND, as in Blizzard's template: the hover art is
    -- opaque, so in the HIGHLIGHT layer (drawn over everything) it hid the
    -- name (seen in game, 2026-12-05). It shows and hides with the mouse.
    Card("BACKGROUND", "UI-Character-Info-OutfitCard", 0.15, 0.15, 0.15, 0.7)
    row.hoverArt = Card("BACKGROUND", "UI-Character-Info-OutfitCard-Hover", 1, 1, 1, 0.1)
    row.hoverArt:SetDrawLayer("BACKGROUND", 1)
    row.hoverArt:Hide()
    row.selectedArt = Card("BACKGROUND", "UI-Character-Info-OutfitCard-Selected", 1, 0.82, 0, 0.25)
    row.selectedArt:SetDrawLayer("BACKGROUND", 2)
    row.selectedArt:Hide()

    row.icon = row:CreateTexture(nil, "ARTWORK", nil, -1)
    row.icon:SetSize(36, 36)
    row.icon:SetPoint("LEFT", row, "LEFT", 4, 0)
    local iconFrame = row:CreateTexture(nil, "ARTWORK", nil, 0)
    iconFrame:SetPoint("CENTER", row.icon, "CENTER")
    Art(iconFrame, "UI-Character-Info-OutfitIcon-Frame", true)

    row.check = row:CreateTexture(nil, "BORDER")
    row.check:SetPoint("RIGHT", row, "RIGHT", -TICK_INSET, 0)
    if not Art(row.check, "UI-Character-Info-Icon-Tick", true) then
        row.check:SetSize(20, 20)
        row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    end

    row.text = row:CreateFontString(nil, "ARTWORK", "GameFontNormalLeft")
    row.text:SetSize(98, 38)
    row.text:SetPoint("LEFT", row, "LEFT", 55, 0)

    row:RegisterForClicks("LeftButtonUp")
    row:RegisterForDrag("LeftButton")
    row:SetScript("OnClick", function()
        if not row.set then return end
        Play("IG_MAINMENU_OPTION_CHECKBOX_ON")
        self:Select(index)
        -- The gamepad follows the mouse: the host may hand the list the
        -- gamepad, and the chevron moves to the clicked card.
        if self.opts.onRowClick then self.opts.onRowClick(index) end
        if self.nav.active and self.nav.index ~= index then
            self.nav.index = index
            self.nav:Update()
        end
    end)
    row:SetScript("OnDoubleClick", function() self:Equip(row.set) end)
    row:SetScript("OnDragStart", function() ns.PickupSet(row.set) end)
    row:SetScript("OnEnter", function()
        row.hoverArt:Show()
        ShowTooltip(row)
    end)
    row:SetScript("OnLeave", function()
        row.hoverArt:Hide()
        ns.HideTooltip()
    end)

    -- What A presses on this card: equip it now.
    row.equipControl = CreateFrame("Button", nil, row)
    row.equipControl:SetScript("OnClick", function() self:Equip(row.set) end)
    row:Hide()
    self.rows[index] = row
end

-- The "+ New Set" card after the sets: a card like the sets' with Blizzard's
-- New Set look (green name, its plus icon), lit like a selected set while
-- the chevron is on it. A on it goes to the host's secure button (the host
-- may lay that button over the card for the mouse; else a mouse click just
-- puts the chevron on it).
function List:CreateNewRow()
    local row = CreateFrame("Button", nil, self.content)
    row:SetSize(ROW_WIDTH, ROW_HEIGHT)
    local function Card(sublevel, atlas, r, g, b, a)
        local texture = row:CreateTexture(nil, "BACKGROUND", nil, sublevel)
        texture:SetSize(CARD_WIDTH, CARD_HEIGHT)
        texture:SetPoint("TOPLEFT", row, "TOPLEFT", CARD_LEFT, 0)
        Art(texture, atlas, false, r, g, b, a)
        return texture
    end
    Card(0, "UI-Character-Info-OutfitCard", 0.15, 0.15, 0.15, 0.7)
    local hover = Card(1, "UI-Character-Info-OutfitCard-Hover", 1, 1, 1, 0.1)
    hover:Hide()
    row.hoverArt = hover
    row.selectedArt = Card(2, "UI-Character-Info-OutfitCard-Selected", 1, 0.82, 0, 0.25)
    row.selectedArt:Hide()
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetPoint("CENTER", row, "LEFT", 22, 0)
    if not Art(row.icon, "UI-Character-Info-Icon-Add", true) then
        row.icon:SetSize(30, 30)
        row.icon:SetTexture("Interface/PaperDollInfoFrame/Character-Plus")
    end
    row.text = row:CreateFontString(nil, "ARTWORK", "GameFontGreen")
    row.text:SetSize(98, 38)
    row.text:SetJustifyH("LEFT")
    row.text:SetPoint("LEFT", row, "LEFT", 55, 0)
    row.text:SetText(NEW_LABEL)
    row:SetScript("OnEnter", function() hover:Show() end)
    row:SetScript("OnLeave", function() hover:Hide() end)
    row:SetScript("OnClick", function()
        if self.opts.onRowClick then self.opts.onRowClick(self.newItem) end
    end)
    row:Hide()
    self.newRow = row
end

-- Up/Down through the cards, wrapping through Close when there is one.
-- (onDownFromLast catches Down on the last card before this applies.)
function List:SetNeighbors(count)
    local items, close = self.items, self.opts.closeButton and CLOSE_ITEM or nil
    local new = self.newRow and self.newItem or nil
    for index = 1, count do
        items[index].neighbors = {
            PADDUP = index > 1 and index - 1 or close or new or count,
            PADDDOWN = index < count and index + 1 or new or close or 1,
            PADDLEFT = index,
            PADDRIGHT = index,
        }
    end
    if new then
        items[new].neighbors = {
            PADDUP = count > 0 and count or new,
            PADDDOWN = close or (count > 0 and 1) or new,
            PADDLEFT = new,
            PADDRIGHT = new,
        }
    end
    if close then
        items[close].neighbors = {
            PADDUP = count > 0 and count or close,
            PADDDOWN = count > 0 and 1 or close,
            PADDLEFT = close,
            PADDRIGHT = close,
        }
    end
end

-- Whether a navigation item is on screen right now.
function List:ItemShown(itemIndex)
    local item = itemIndex and self.items[itemIndex]
    return item ~= nil and item.anchor:IsShown()
end

-- Reads the sets and lays the cards out. Returns how many there are.
-- fresh: start over on the worn set (when the list opens), instead of
-- keeping the selection.
function List:Populate(fresh)
    local selectedID = not fresh and self:SelectedSet() and self:SelectedSet().id
    -- A Save waiting for its second press doesn't outlive the list closing.
    if fresh then self:DisarmSave() end
    self.sets = ns.GetSets()
    local count = math.min(#self.sets, MAX_SETS)
    local selected, worn
    for index, row in ipairs(self.rows) do
        local set = index <= count and self.sets[index] or nil
        row.set = set
        row:SetShown(set ~= nil)
        if set then
            row.text:SetText(set.name)
            -- Red: some of the set's items are in neither the bags nor the bank.
            local color = set.numLost > 0 and RED_FONT_COLOR or NORMAL_FONT_COLOR
            if color and color.GetRGB then row.text:SetTextColor(color:GetRGB()) end
            row.icon:SetTexture(set.icon)
            row.check:SetShown(set.isEquipped)
            if set.id == selectedID then selected = index end
            if set.isEquipped and not worn then worn = index end
        end
    end
    self.empty:SetShown(count == 0)
    -- The New Set card goes after the cards, or under the empty-list text.
    local top, rows = 0, count
    if self.newRow then
        if count == 0 then top = self:EmptyHeight() + ROW_GAP end
        self.newRow:ClearAllPoints()
        self.newRow:SetPoint("TOPLEFT", self.content, "TOPLEFT", self.cardsLeft, -(top + count * ns.ROW_PITCH))
        self.newRow:Show()
        rows = count + 1
    end
    self.content:SetHeight(math.max(1, top + rows * ns.ROW_PITCH - ROW_GAP + BOTTOM_MARGIN))
    self.count = count
    self.canBind = ns.CanBindToGamepadBar()
    self:SetNeighbors(count)
    -- Keep the selection on the same set; else the worn one, else the first.
    -- (Selecting another set cancels a Save waiting for its second press.)
    self:Select(selected or worn or (count > 0 and 1 or nil))
    self:UpdateScroll()
    return count
end

function List:EmptyHeight()
    return 8 + math.max(60, self.empty:GetStringHeight() or 0)
end

-- The height the list needs: the cards, or the empty-list text.
function List:Height()
    if self.count == 0 and not self.newRow then return self:EmptyHeight() end
    return self.content:GetHeight()
end

-- Whether there's anything to put the chevron on: a set, or New Set.
function List:HasItems()
    return (self.count or 0) > 0 or self.newRow ~= nil
end

-- A ScrollFrame keeps clipping to its child's old size until told it changed.
function List:UpdateScroll()
    local scroll = self.scroll
    if scroll.UpdateScrollChildRect then scroll:UpdateScrollChildRect() end
    local range = scroll.GetVerticalScrollRange and scroll:GetVerticalScrollRange() or 0
    if (scroll:GetVerticalScroll() or 0) > range then scroll:SetVerticalScroll(range) end
end

-- Focus starts on the selected card (the worn set when the list opens).
function List:StartItem()
    if (self.count or 0) > 0 then return self.selected or 1 end
    if self.newRow then return self.newItem end
    return self.opts.closeButton and CLOSE_ITEM or nil
end

-- Redraws after sets or gear change. The navigator keeps its place; if that
-- card has just gone (a set was deleted), it moves to the selected one.
function List:Refresh()
    self:Populate()
    local nav = self.nav
    if self.opts.navWindow:IsShown() then
        if not self:ItemShown(nav.index) then nav.index = self:StartItem() or 1 end
        nav:Update()
    end
end

function ns.CreateSetList(opts)
    local list = setmetatable({ opts = opts, rows = {}, items = {}, sets = {}, count = 0 }, List)
    local width = opts.width or ns.SET_LIST_WIDTH
    list.width = width

    local scroll = CreateFrame("ScrollFrame", nil, opts.parent)
    scroll:SetWidth(width)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width, 1)
    scroll:SetScrollChild(content)
    -- The host sizes the scroll frame after this (anchors, heights).
    scroll:SetScript("OnSizeChanged", function() list:UpdateScroll() end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(frame, delta)
        local range = frame:GetVerticalScrollRange() or 0
        local offset = (frame:GetVerticalScroll() or 0) - delta * ns.ROW_PITCH
        frame:SetVerticalScroll(math.max(0, math.min(offset, range)))
    end)
    list.scroll, list.content = scroll, content

    list.empty = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    list.empty:SetWidth(width)
    list.empty:SetJustifyH("CENTER")
    list.empty:SetPoint("TOP", content, "TOP", 0, -4)
    list.empty:SetText(opts.emptyText or "")
    list.empty:Hide()

    list.cardsLeft = math.max(0, math.floor((width - ns.CARD_SPAN) / 2))
    for index = 1, MAX_SETS do list:CreateRow(index) end
    if opts.newSetButton then list:CreateNewRow() end

    local nav = Kit.CreateFocusNavigator(opts.navWindow, {
        onClose = opts.onClose,
        titlePlate = opts.titlePlate,
        -- Override bindings only: the list never captures the gamepad, so
        -- the sticks, triggers and shoulder buttons keep working.
        bindingsOnly = true,
        keyTargets = opts.keyTargets,
        extraKeys = { DELETE_KEY },
        scrollFrame = scroll,
        content = content,
    })
    list.nav = nav
    for index, row in ipairs(list.rows) do
        list.items[index] = { kind = "button", anchor = row, offset = 2, control = row.equipControl,
            label = EQUIP_LABEL }
        nav:AddItem(list.items[index])
    end
    if opts.closeButton then
        list.items[CLOSE_ITEM] = { kind = "close", anchor = opts.closeButton, offset = 2, noScroll = true }
        nav:AddItem(list.items[CLOSE_ITEM])
    end
    if list.newRow then
        -- A goes straight to the host's secure button (see newSetButton).
        list.newItem = (opts.closeButton and CLOSE_ITEM or MAX_SETS) + 1
        list.items[list.newItem] = { kind = "button", anchor = list.newRow, offset = 2,
            secureButton = opts.newSetButton, label = NEW_LABEL }
        nav:AddItem(list.items[list.newItem])
    end

    -- The focused card is the selected one; the face buttons act on it, and
    -- the legend lists them. D-pad Left from a card goes to the host (the
    -- side panel hands the gamepad back to the Character window). These wrap
    -- the navigator on this instance only; GamepadKit stays unchanged.
    local function OnCard(navigator)
        local index = navigator.index
        return index and index <= MAX_SETS and list.rows[index].set and index or nil
    end
    local backLabel = opts.backLabel or ns.GameString("CLOSE", "Close")
    local update = nav.Update
    nav.Update = function(navigator)
        local index = navigator.active and OnCard(navigator)
        if index then list:Select(index) end
        update(navigator)
        list:ShowSelection()
        local onNew = navigator.active and list.newRow and navigator.index == list.newItem
        if onNew and navigator.legend and navigator.legend:IsShown() then
            list:CancelDelete()
            if list.holdRing then list.holdRing:Hide() end
            local text = navigator.legend.text
            text:SetText(Kit.Prompt("PAD1", NEW_LABEL, LEGEND_GLYPH_SIZE, "A") .. LEGEND_SPACER
                .. Kit.Prompt("PAD2", backLabel, LEGEND_GLYPH_SIZE, "B"))
            navigator.legend:SetWidth(math.max(200, (text:GetStringWidth() or 0) + 56))
            return
        end
        if not (index and navigator.legend and navigator.legend:IsShown()) then
            list:CancelDelete()
            if list.holdRing then list.holdRing:Hide() end
            return
        end
        local set = list.rows[index].set
        local prompts = {}
        if not set.isEquipped then prompts[#prompts + 1] = Kit.Prompt("PAD1", EQUIP_LABEL, LEGEND_GLYPH_SIZE, "A") end
        if list.canBind then prompts[#prompts + 1] = Kit.Prompt("PAD3", BIND_LABEL, LEGEND_GLYPH_SIZE, "X") end
        prompts[#prompts + 1] = Kit.Prompt("PAD4", list.saveArmed and (SAVE_LABEL .. "?") or SAVE_LABEL,
            LEGEND_GLYPH_SIZE, "Y")
        -- The legend up to and including the View glyph (the width of text
        -- ending in spaces leaves the spaces out, so the glyph ends it).
        local through = table.concat(prompts, LEGEND_SPACER) .. LEGEND_SPACER
            .. Kit.Glyph(DELETE_KEY, LEGEND_GLYPH_SIZE, "View")
        prompts[#prompts + 1] = Kit.Prompt(DELETE_KEY, DELETE_LABEL, LEGEND_GLYPH_SIZE, "View")
        prompts[#prompts + 1] = Kit.Prompt("PAD2", backLabel, LEGEND_GLYPH_SIZE, "B")
        local text = navigator.legend.text
        text:SetText(table.concat(prompts, LEGEND_SPACER))
        navigator.legend:SetWidth(math.max(200, (text:GetStringWidth() or 0) + 56))
        list:PlaceHoldRing(through)
    end
    local handle = nav.HandleButton
    nav.HandleButton = function(navigator, key, down)
        local index = OnCard(navigator)
        if index then
            if key == "PADDLEFT" and opts.onLeft then
                opts.onLeft()
                return true
            elseif key == "PADDRIGHT" and opts.onRight then
                opts.onRight()
                return true
            elseif key == "PADDUP" and index == 1 and opts.onUpFromFirst and opts.onUpFromFirst() ~= false then
                return true
            elseif key == "PADDDOWN" and index == list.count and not list.newRow and opts.onDownFromLast
                and opts.onDownFromLast() ~= false then
                return true
            elseif key == "PAD3" then
                local set = list.rows[index].set
                if list.canBind and opts.onBind and not InCombatLockdown() then opts.onBind(set) end
                return true
            elseif key == "PAD4" then
                list:Save()
                navigator:Update()
                return true
            elseif key == DELETE_KEY then
                if down then list:BeginDelete() else list:CancelDelete() end
                return true
            end
        end
        if key == DELETE_KEY then
            if not down then list:CancelDelete() end
            return true
        end
        -- On New Set: Down (and Up with no sets) and Left leave as from a card.
        if list.newRow and navigator.index == list.newItem then
            if key == "PADDLEFT" and opts.onLeft then
                opts.onLeft()
                return true
            elseif key == "PADDDOWN" and opts.onDownFromLast and opts.onDownFromLast() ~= false then
                return true
            elseif key == "PADDUP" and list.count == 0 and opts.onUpFromFirst and opts.onUpFromFirst() ~= false then
                return true
            elseif key == "PADDRIGHT" or key == "PAD3" or key == "PAD4" then
                return true
            end
        end
        return handle(navigator, key)
    end
    list.holdRing = ns.CreateHoldRing(nav.legend, LEGEND_GLYPH_SIZE)
    return list
end

-- Puts the hold ring over the View glyph in the footer: `through` is the
-- legend text up to and including that glyph, measured in the legend's font.
function List:PlaceHoldRing(through)
    local ring, legend = self.holdRing, self.nav.legend
    if not ring then return end
    ring.measure:SetText(through)
    local width = ring.measure:GetStringWidth() or 0
    ring:ClearAllPoints()
    ring:SetPoint("CENTER", legend.text, "LEFT", width - ring.glyphSize / 2, 0)
    ring:Show()
end

-- Blizzard's press-and-hold marker and fill ring for a footer button
-- (InputIconTextureFrameTemplate, Blizzard_SharedXML InputIconTexture.xml),
-- built from the same art on our own frame: that template registers itself
-- with Blizzard's input icon manager when it loads.
function ns.CreateHoldRing(legend, size)
    -- The ring covers the button art exactly (its textures share the art's
    -- bounds in Blizzard's template), centered on the glyph.
    local ring = CreateFrame("Frame", nil, legend)
    ring.glyphSize = size
    ring:SetSize(size, size)
    ring:SetFrameLevel(legend:GetFrameLevel() + 2)
    ring.measure = legend:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    ring.measure:Hide()
    local function Art(layer, sublevel, atlas)
        local texture = ring:CreateTexture(nil, layer, nil, sublevel)
        texture:SetAllPoints()
        if Kit.AtlasExists(atlas) then texture:SetAtlas(atlas) end
        return texture
    end
    ring.indicatorBG = Art("BACKGROUND", 0, "gamepad-press&hold-indicator-BG")
    ring.indicator = Art("ARTWORK", 1, "gamepad-press&hold-indicator")
    ring.loadBarBG = Art("BACKGROUND", 1, "gamepad-press&hold-loadBar-BG")
    ring.loadBarGlow = Art("BACKGROUND", 2, "gamepad-press&hold-loadBar-glw-BG")
    ring.loadBar = Art("ARTWORK", 0, "gamepad-press&hold-loadBar")
    ring.loadBar:SetRotation(math.pi)
    ring.spinnerTip = Art("ARTWORK", 2, "gamepad-press&hold-spinnerTip")

    local anim = ring:CreateAnimationGroup()
    anim:SetToFinalAlpha(true)
    local spin = anim:CreateAnimation("Rotation")
    spin:SetTarget(ring.spinnerTip)
    spin:SetDegrees(-360)
    spin:SetOrigin("CENTER", 0, 0)
    local ok, fill = pcall(anim.CreateAnimation, anim, "RadialProgress")
    if ok and fill then
        fill:SetTarget(ring.loadBar)
        if fill.SetFromPercent then fill:SetFromPercent(0) end
        if fill.SetToPercent then fill:SetToPercent(1) end
    else
        fill = nil
    end
    local glow = anim:CreateAnimation("Alpha")
    glow:SetTarget(ring.loadBarGlow)
    glow:SetFromAlpha(0)
    glow:SetToAlpha(1)
    ring.anim, ring.parts = anim, { spin, fill, glow }

    -- Idle: the hold marker. Holding: the fill ring.
    local function Holding(on)
        ring.indicatorBG:SetShown(not on)
        ring.indicator:SetShown(not on)
        ring.loadBarBG:SetShown(on)
        ring.loadBarGlow:SetShown(on)
        ring.loadBar:SetShown(on)
        ring.spinnerTip:SetShown(on)
    end
    ring.Holding = Holding
    anim:SetScript("OnFinished", function() Holding(false) end)
    anim:SetScript("OnStop", function() Holding(false) end)
    function ring:Begin(duration)
        Holding(true)
        for _, part in pairs(self.parts) do part:SetDuration(duration) end
        self.anim:Play()
        self.holding = true
    end
    function ring:End()
        self.holding = false
        if self.anim:IsPlaying() then self.anim:Stop() end
        Holding(false)
    end
    Holding(false)
    ring:Hide()
    return ring
end
