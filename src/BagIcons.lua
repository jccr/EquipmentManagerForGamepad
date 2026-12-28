local _, ns = ...

-- ---------------------------------------------------------------------------
-- A set's icon on the bag and bank items that belong to it
-- ---------------------------------------------------------------------------
-- Gear in your bags or bank that's part of a saved set carries that set's icon,
-- small, in the bottom right corner, where a stack shows its quantity. Gear
-- has no quantity, so the corner is free. Ammo can't be in a set (sets hold
-- slots 1 to 19; ammo is slot 0). Thrown weapons might be both in a set and
-- stacked, so on a button showing a quantity the icon sits just above it.
--
-- An item in several sets shows the first two, in the list's order: the first
-- in the corner, the second to its left. The settings can make that one or
-- three, change the size, or turn the icons off. The third goes above the
-- first, since three don't fit in a row. Above a quantity there's no height
-- left for it, so there it's left out.
--
-- Nothing of Blizzard's is hooked: a watcher on our own frame reads which
-- item buttons are on screen and which bag slot each stands for. Our textures are
-- plain regions of the button, not a child frame, and are kept in our own
-- table rather than in a field on the button. That way Blizzard's gamepad
-- code never meets anything of ours when it walks frames and reads fields.
local Kit = ns.GamepadKit
local Readable = ns.Readable

-- Bag and bank buttons are 37x37 (ItemButton,
-- Blizzard_ItemButton/Shared/ItemButtonTemplate.xml). The set list's icon is
-- 36 wide with its frame at the atlas's own size; both shrink together,
-- to the size in the settings.
local LIST_ICON_SIZE = 36
local FRAME_ATLAS = "UI-Character-Info-OutfitIcon-Frame"
-- Only Blizzard's art: a drawn gold outline and a soft shadow were both tried
-- for contrast and didn't fit the game's look (the user, 2026-12-27).
-- Far enough in to leave the item's quality border uncovered.
local INSET = 3
-- Clears the quantity (NumberFontNormal, 2 above the button's bottom).
local ABOVE_COUNT = 16
-- The most icons the settings allow, with a pixel of frame on each side
-- between them.
local MAX_ICONS, GAP = ns.ranges.maxIcons[2], 2

-- marks[button] = { first icon's mark, second's, third's }, each made when needed.
local marks = setmetatable({}, { __mode = "k" })

-- Drawn over the item's quality border (OVERLAY 0) and under the bag search's
-- dimming (OVERLAY 4), so a search dims it too. Returns the mark: its icon,
-- every texture it's made of (parts), and the frame's full size, if there is
-- one. SizeMark sizes it.
local function CreateMark(button)
    local icon = button:CreateTexture(nil, "OVERLAY", nil, 2)
    local mark = { icon = icon, parts = { icon } }
    local info = Kit.AtlasExists(FRAME_ATLAS) and C_Texture.GetAtlasInfo(FRAME_ATLAS)
    if info and info.width and info.height then
        local frame = button:CreateTexture(nil, "OVERLAY", nil, 3)
        frame:SetPoint("CENTER", icon, "CENTER")
        frame:SetAtlas(FRAME_ATLAS)
        mark.frame, mark.frameWidth, mark.frameHeight = frame, info.width, info.height
        mark.parts[2] = frame
    end
    return mark
end

local function SizeMark(mark, size)
    if mark.size == size then return end
    mark.size = size
    mark.icon:SetSize(size, size)
    if mark.frame then
        local scale = size / LIST_ICON_SIZE
        mark.frame:SetSize(mark.frameWidth * scale, mark.frameHeight * scale)
    end
end

-- setIcons: the sets' icons (up to MAX_ICONS), or nil for none.
local function MarkButton(button, setIcons)
    local own = marks[button]
    if not own then
        if not setIcons then return end
        own = {}
        marks[button] = own
    end
    local db = ns.DB()
    local size, limit = db.iconSize, db.maxIcons
    local stacked = button.Count and button.Count:IsShown()
    if stacked then limit = math.min(limit, 2) end
    for i = 1, MAX_ICONS do
        local texture, mark = setIcons and i <= limit and setIcons[i] or nil, own[i]
        if texture and not mark then
            mark = CreateMark(button)
            own[i] = mark
        end
        if texture then
            SizeMark(mark, size)
            mark.icon:SetTexture(texture)
            mark.icon:ClearAllPoints()
            local left, up = i == 2 and size + GAP or 0, i == 3 and size + GAP or 0
            mark.icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -INSET - left,
                (stacked and ABOVE_COUNT or INSET) + up)
        end
        for _, part in ipairs(mark and mark.parts or {}) do part:SetShown(texture ~= nil) end
    end
end

-- icons[bag][slot] = the icons of the first sets it's in. The bank's bags have numbers of their
-- own, after the carried ones. Read again after any change to sets,
-- gear or bags (stale), and whenever a bag or the bank opens.
local icons, stale = {}, true

local function ReadSets()
    icons, stale = {}, false
    local getLocations = C_EquipmentSet and C_EquipmentSet.GetItemLocations
    local unpackLocation = rawget(_G, "EquipmentManager_GetLocationData")
    if not (getLocations and unpackLocation) then return end
    for _, set in ipairs(ns.GetSets()) do
        local ok, locations = pcall(getLocations, set.id)
        if ok and type(locations) == "table" and Readable(locations) then
            for _, location in pairs(locations) do
                -- Empty, ignored and missing slots have placeholder numbers
                -- without the "in a bag" flag, as do items being worn. The
                -- bank's bags have that flag too.
                local data = type(Readable(location)) == "number" and unpackLocation(location)
                if data and data.isBags then
                    local bag = icons[data.bag] or {}
                    icons[data.bag] = bag
                    local setIcons = bag[data.slot] or {}
                    bag[data.slot] = setIcons
                    if #setIcons < MAX_ICONS then setIcons[#setIcons + 1] = set.icon end
                end
            end
        end
    end
end

-- Blizzard's bag windows: one per bag, and the combined one, which is what
-- the gamepad UI always uses.
local windows = {}
local container = rawget(_G, "ContainerFrameContainer")
for _, frame in ipairs(container and container.ContainerFrames or {}) do windows[#windows + 1] = frame end
windows[#windows + 1] = rawget(_G, "ContainerFrameCombinedBags")
-- The bank (BankPanelMixin, Mainline/BankFrameTemplates.lua). Its buttons name
-- their bag and slot differently, and it lists them from a pool (the button
-- first), where a bag window lists them by number.
local bankFrame = rawget(_G, "BankFrame")
local bank = bankFrame and bankFrame.BankPanel
windows[#windows + 1] = bank

-- Turned off (on is false), the button is still gone over, to take away icons
-- drawn before.
local function MarkSlot(button, bagID, slot, on)
    local bag = on and icons[bagID]
    MarkButton(button, bag and bag[slot] or nil)
end

local function MarkWindows()
    if stale then ReadSets() end
    local db = ns.DB()
    for _, window in ipairs(windows) do
        if window:IsVisible() and window.EnumerateValidItems then
            if window == bank then
                for button in window:EnumerateValidItems() do
                    MarkSlot(button, button:GetBankTabID(), button:GetContainerSlotID(), db.bankIcons)
                end
            else
                for _, button in window:EnumerateValidItems() do
                    MarkSlot(button, button:GetBagID(), button:GetID(), db.bagIcons)
                end
            end
        end
    end
end

-- Buttons are reused for other slots as bags open, collapse and resize, and as
-- the bank turns pages, without an event to tell us. So what's open is gone
-- over every 0.1 s, and at once when something opens or changed.
local watcher = CreateFrame("Frame")
local wasShown, sinceMark = {}, 0
watcher:SetScript("OnUpdate", function(_, elapsed)
    local anyShown, opened = false, false
    for _, window in ipairs(windows) do
        -- Visible, not just shown: the bank panel stays shown inside the
        -- closed bank window.
        local shown = window:IsVisible()
        if shown then
            anyShown = true
            if not wasShown[window] then opened = true end
        end
        wasShown[window] = shown
    end
    if not anyShown then return end
    if opened then stale = true end
    sinceMark = sinceMark + elapsed
    if not stale and sinceMark < 0.1 then return end
    sinceMark = 0
    local ok, err = pcall(MarkWindows)
    if not ok then ns.lastError = tostring(err) end
end)

function ns.RefreshBagIcons() stale = true end
ns.bagMarks = marks
