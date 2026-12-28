-- WoW API stand-ins for Equipment Manager for Gamepad's full-load test. Frames remember what
-- matters to the tests (shown, alpha, scripts, events, values); any other
-- widget method that looks like a setter is a no-op. Tests drive the game
-- state through the globals in CAPS below. Model only what the addon uses,
-- and add to it as the addon grows.

local Widget = {}
Widget.__index = function(_, k)
    local v = rawget(Widget, k)
    if v ~= nil then return v end
    if type(k) == "string" and (k:match("^Set") or k:match("^Enable") or k:match("^Register") or k:match("^Start")
        or k:match("^Stop") or k:match("^Clear")) then
        return function() end
    end
end
-- New frames and regions start shown, as in the client.
local function New(kind, name) return setmetatable({ kind = kind, name = name, scripts = {}, events = {}, shown = true }, Widget) end
function Widget:Show() self.shown = true end
function Widget:Hide() self.shown = false end
function Widget:SetShown(v) self.shown = v and true or false end
function Widget:IsShown() return self.shown == true end
function Widget:IsVisible() return self.shown == true end
function Widget:SetAlpha(a) self.alpha = a end
function Widget:GetAlpha() return self.alpha or 1 end
function Widget:SetScript(name, fn) self.scripts[name] = fn end
function Widget:GetScript(name) return self.scripts[name] end
function Widget:SetText(t) self.text = t end
function Widget:GetText() return self.text end
function Widget:SetPoint(...) self.point = { ... } end
function Widget:SetFrameLevel(l) self.level = l end
function Widget:GetFrameLevel() return self.level or 1 end
function Widget:SetTexture(t) self.texture = t return true end
function Widget:GetTexture() return self.texture end
-- The real client refuses events it doesn't have: so does the stub.
function Widget:RegisterEvent(e) if not KNOWN_EVENTS[e] then error("Attempt to register unknown event \"" .. e .. "\"") end self.events[e] = true end
function Widget:RegisterUnitEvent(e) self.events[e] = true end
function Widget:CreateTexture() return New("Texture") end
function Widget:CreateFontString() return New("FontString") end
function Widget:CreateAnimation() return New("Animation") end
function Widget:CreateAnimationGroup() return New("AnimationGroup") end
function Widget:Play() self.playing = true end
function Widget:Stop() self.playing = false end
function Widget:IsPlaying() return self.playing == true end
-- StatusBars: the value may be SECRET (the game accepts it; nothing reads it).
function Widget:SetStatusBarTexture(t) self.fill = New("Texture"); self.fill.texture = t end
function Widget:GetStatusBarTexture() return self.fill end
function Widget:SetMinMaxValues(lo, hi) self.min, self.max = lo, hi end
function Widget:SetValue(v)
    if v ~= SECRET and type(v) ~= "number" then error("bad value " .. tostring(v)) end
    self.value = v
end

FRAMES = {}
KNOWN_EVENTS = {
    ADDON_LOADED = true, PLAYER_ENTERING_WORLD = true, PLAYER_REGEN_ENABLED = true, PLAYER_REGEN_DISABLED = true,
    PLAYER_LOGOUT = true, SPELLS_CHANGED = true, UNIT_AURA = true,
}
function CreateFrame(kind, name)
    local frame = New(kind, name)
    FRAMES[#FRAMES + 1] = frame
    if name then _G[name] = frame end
    return frame
end
UIParent = CreateFrame("Frame", "UIParent")

-- Secret values: SECRET stands in for any restricted answer.
SECRET = setmetatable({}, { __tostring = function() return "<secret>" end })
issecretvalue = function(v) return v == SECRET end

CLASS = "SHAMAN"
COMBAT = false
function UnitClass() return "Shaman", CLASS end
function InCombatLockdown() return COMBAT end
NOW = 100
function GetTime() return NOW end
function CopyTable(t) local c = {} for k, v in pairs(t) do c[k] = type(v) == "table" and CopyTable(v) or v end return c end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function Mixin(object, ...) for i = 1, select("#", ...) do for k, v in pairs((select(i, ...))) do object[k] = v end end return object end
PRINTED = {}
print = function(...) PRINTED[#PRINTED + 1] = table.concat({ ... }, " ") end
SlashCmdList = {}
C_AddOns = { IsAddOnLoaded = function() return true end, LoadAddOn = function() end }

SPELL_NAMES = {}
C_Spell = {
    GetSpellName = function(id) return SPELL_NAMES[id] end,
    GetSpellTexture = function() return 136048 end,
}

-- Sounds.
SOUNDKIT = { RAID_WARNING = 8959 }
PLAYED = {}
function PlaySound(id) PLAYED[#PLAYED + 1] = "sound:" .. id return true, 1 end

-- Timers: tickers wait in TICKERS (Tick() runs each once); After(0)
-- callbacks wait in NEXT_FRAME (NextFrame() runs them).
TICKERS, NEXT_FRAME = {}, {}
C_Timer = {
    NewTicker = function(_, fn) local t = { fn = fn } function t:Cancel() self.cancelled = true end
        TICKERS[#TICKERS + 1] = t return t end,
    After = function(_, fn) NEXT_FRAME[#NEXT_FRAME + 1] = fn end,
}
function Tick() for _, t in ipairs(TICKERS) do if not t.cancelled then t.fn() end end end
function NextFrame() local due = NEXT_FRAME NEXT_FRAME = {} for _, fn in ipairs(due) do fn() end end

-- Settings: records the controls (CONTROLS, in order) and the settings
-- (SETTINGS[variable]).
CONTROLS = {}
local function Record(kind) return function(_, setting) CONTROLS[#CONTROLS + 1] = { kind = kind, setting = setting } return {} end end
Settings = { VarType = { Boolean = "boolean", Number = "number", String = "string" } }
function Settings.RegisterVerticalLayoutCategory(name)
    return { GetID = function() return 7 end, name = name }, { AddInitializer = function(_, i) CONTROLS[#CONTROLS + 1] = { kind = i.header and "header" or i.keybinding and "keybinding" or "button", init = i } end }
end
SETTINGS = {}
function Settings.RegisterProxySetting(_, var, _, name, _, get, set)
    local setting = { var = var, name = name, GetValue = get, SetValue = function(_, v) set(v) end }
    SETTINGS[var] = setting
    return setting
end
Settings.CreateCheckbox = Record("checkbox")
Settings.CreateDropdown = Record("dropdown")
Settings.CreateSlider = Record("slider")
Settings.CreateSliderOptions = function() return { SetLabelFormatter = function() end } end
Settings.CreateControlTextContainer = function() local d = {} return { Add = function(_, v, l) d[#d + 1] = { value = v, label = l } end, GetData = function() return d end } end
Settings.RegisterAddOnCategory = function() end
Settings.OpenToCategory = function(id) OPENED = id end
function CreateSettingsButtonInitializer(name, text, onClick) return { name = name, onClick = onClick } end
function CreateSettingsListSectionHeaderInitializer(text) return { header = text } end

-- ---------------------------------------------------------------------------
-- Equipment Manager for Gamepad additions
-- ---------------------------------------------------------------------------

-- Scripts: Show/Hide run OnShow/OnHide on a change, like the client;
-- HookScript chains; Click runs OnClick.
function Widget:Show()
    if self.shown then return end
    self.shown = true
    if self.scripts.OnShow then self.scripts.OnShow(self) end
end
function Widget:Hide()
    if self.shown == false then return end
    local was = self.shown
    self.shown = false
    if was and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function Widget:SetShown(v) if v then self:Show() else self:Hide() end end
function Widget:HookScript(name, fn)
    local old = self.scripts[name]
    self.scripts[name] = old and function(...) old(...) fn(...) end or fn
end
function Widget:Click(button) if self.scripts.OnClick then self.scripts.OnClick(self, button or "LeftButton", true) end end
function Widget:GetName() return self.name end
function Widget:GetStringWidth() return 100 end
function Widget:GetStringHeight() return 40 end
function Widget:SetHeight(h) self.height = h end
function Widget:SetSize(w, h) self.width, self.height = w, h end
function Widget:GetHeight() return self.height or 0 end
for _, e in ipairs({ "EQUIPMENT_SETS_CHANGED", "EQUIPMENT_SWAP_FINISHED", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE",
    "GAME_PAD_CONNECTED", "GAME_PAD_DISCONNECTED", "GAME_PAD_ACTIVE_CHANGED" }) do KNOWN_EVENTS[e] = true end

UISpecialFrames = {}
SOUNDKIT.IG_CHARACTER_INFO_TAB = 841
local function Color(r, g, b) return { r = r, g = g, b = b, GetRGB = function() return r, g, b end } end
RED_FONT_COLOR, NORMAL_FONT_COLOR, YELLOW_FONT_COLOR = Color(1, 0.1, 0.1), Color(1, 0.82, 0), Color(1, 1, 0)
MESSAGES = {}
UIErrorsFrame = CreateFrame("Frame", "UIErrorsFrame")
function UIErrorsFrame:AddMessage(text) MESSAGES[#MESSAGES + 1] = text end
GameTooltip = CreateFrame("GameTooltip", "GameTooltip")
function GameTooltip:SetEquipmentSet(id) self.setID = id end
C_Texture = { GetAtlasInfo = function() return {} end }
CASTING = nil
function UnitCastingInfo() return CASTING end

-- Equipment sets: SETS in the game's order, { id, name, icon, equipped, lost,
-- spec, locked }. UseEquipmentSet records EQUIPPED.
SETS = {}
local function FindSet(id) for _, s in ipairs(SETS) do if s.id == id then return s end end end
C_EquipmentSet = {
    GetEquipmentSetIDs = function() local ids = {} for i, s in ipairs(SETS) do ids[i] = s.id end return ids end,
    GetEquipmentSetInfo = function(id)
        local s = FindSet(id)
        if not s then return nil end
        return s.name, s.icon or 134400, s.id, s.equipped and true or false, 10, s.equipped and 10 or 4, 6, s.lost or 0, 0
    end,
    GetEquipmentSetAssignedSpec = function(id) local s = FindSet(id) return s and s.spec end,
    EquipmentSetContainsLockedItems = function(id) local s = FindSet(id) return s and s.locked or false end,
    UseEquipmentSet = function(id) EQUIPPED = id return true end,
    PickupEquipmentSet = function(id) local s = FindSet(id) CURSOR = s and { "equipmentset", s.name } end,
    CanUseEquipmentSets = function() return true end,
    GetEquipmentSetID = function(name) for _, s in ipairs(SETS) do if s.name == name then return s.id end end end,
    ModifyEquipmentSet = function(id, name, icon) local s = FindSet(id) if s then s.name, s.icon = name, icon end end,
    GetNumEquipmentSets = function() return #SETS end,
    CreateEquipmentSet = function(name, icon)
        local id = 100
        for _, s in ipairs(SETS) do id = math.max(id, s.id + 1) end
        SETS[#SETS + 1] = { id = id, name = name, icon = icon }
    end,
    DeleteEquipmentSet = function(id)
        for i, s in ipairs(SETS) do if s.id == id then table.remove(SETS, i) DELETED = id return end end
    end,
}

-- Action bars: the cursor, PlaceAction and what a slot holds.
ACTIONS = {}
function ClearCursor() CURSOR = nil end
function PlaceAction(slot) if CURSOR then ACTIONS[slot] = CURSOR end end
function GetActionInfo(slot) local a = ACTIONS[slot] if a then return a[1], a[2] end end

-- Gamepad: PAD_ACTIVE (connected and on), GAMEPAD_BAR (Blizzard's gamepad
-- action bars on screen). Bindings: BINDINGS[command] = { keys };
-- override bindings in OVERRIDES[key] = { owner, button }; Press(key)
-- clicks what a key is bound to.
PAD_ACTIVE = false
C_GamePad = {
    IsEnabled = function() return PAD_ACTIVE end,
    GetActiveDeviceID = function() return PAD_ACTIVE and 1 or -1 end,
    GetAllDeviceIDs = function() return PAD_ACTIVE and { 1 } or {} end,
    -- RIGHT_STICK_Y: the right stick ("Camera"), -1 (down) to 1 (up).
    GetDeviceMappedState = function()
        return { buttons = {}, axes = {}, stickCount = 2,
            sticks = { { x = 0, y = 0, len = 0 }, { x = 0, y = RIGHT_STICK_Y or 0, len = math.abs(RIGHT_STICK_Y or 0) } } }
    end,
    StickIndexToConfigName = function(i) return i == 0 and "Movement" or "Camera" end,
    ButtonIndexToBinding = function() return "" end,
    AxisIndexToConfigName = function() return "" end,
}
BINDINGS = {}
local actionKeys = { "PADDUP", "PADDRIGHT", "PADDDOWN", "PADDLEFT", "PAD1", "PAD2", "PAD3", "PAD4" }
for i, key in ipairs(actionKeys) do BINDINGS["GAMEPADACTIONBUTTON" .. i] = { key } end
function GetBindingKey(command) local keys = BINDINGS[command] if keys then return table.unpack(keys) end end
function GetBindingText(key) return key end
OVERRIDES = {}
function SetOverrideBindingClick(owner, _, key, button) OVERRIDES[key] = { owner = owner, button = button } end
function ClearOverrideBindings(owner) for key, o in pairs(OVERRIDES) do if o.owner == owner then OVERRIDES[key] = nil end end end
-- Letting go of a key: a click with down = false (for buttons registered
-- for AnyUp).
function Release(key)
    local o = OVERRIDES[key]
    if not o then return false end
    local button = _G[o.button]
    if button.clicks and #button.clicks == 2 then button:Click("LeftButton", false) end
    return true
end
function Press(key)
    local o = OVERRIDES[key]
    if not o then return false end
    -- A button that only takes releases gets its click right away.
    local button = _G[o.button]
    button:Click("LeftButton", not (button.clicks and button.clicks[1] == "AnyUp"))
    return true
end
GAMEPAD_BAR = false
local function Bar(base)
    return { GetActionButtonByIndex = function(_, i) return { CalculateAction = function() return base + i end } end }
end
local padBar = CreateFrame("Frame", "GamepadMainActionBarFrame")
padBar.PageUnit = { actionBars = { topBar = Bar(100), leftBar = Bar(110), rightBar = Bar(120), bottomBar = Bar(130) } }
function padBar:IsShown() return GAMEPAD_BAR end

-- The key binding list (Key Bindings > AddOns).
BINDING_LIST = { "CLICK EquipmentManagerForGamepadToggle:LeftButton" }
function GetNumBindings() return #BINDING_LIST end
function GetBinding(i) return BINDING_LIST[i] end
function CreateKeybindingEntryInitializer(index) return { keybinding = index } end

-- Scroll frames (positions unknown offline: FocusNav skips scrolling).
function Widget:GetTop() return self.rect and self.rect.top end
function Widget:GetBottom() return self.rect and self.rect.bottom end
function Widget:GetLeft() return self.rect and self.rect.left end
function Widget:GetRight() return self.rect and self.rect.right end
function Widget:GetVerticalScroll() return self.scroll or 0 end
function Widget:SetVerticalScroll(v) self.scroll = v end
function Widget:GetVerticalScrollRange() return 0 end
function Widget:GetFrameStrata() return self.strata or "MEDIUM" end
function Widget:SetFrameStrata(s) self.strata = s end

-- The Character window: CHARACTER_TAB_OPEN says whether its Equipment
-- Manager tab is on screen; GAMEPAD_UI whether the gamepad UI is on.
GAMEPAD_UI = false
InputUtil = { IsGamepadUIEnabled = function() return GAMEPAD_UI end }
CharacterFrame = CreateFrame("Frame", "CharacterFrame")
PaperDollFrame = CreateFrame("Frame", "PaperDollFrame")
PaperDollFrame.EquipmentManagerPane = CreateFrame("Frame")
PaperDollFrame.EquipmentManagerPane.ScrollBox = CreateFrame("Frame")
function PaperDollFrame.EquipmentManagerPane:IsVisible() return CHARACTER_TAB_OPEN == true end
-- The right side's tab buttons and host; Blizzard's tab opens the pane.
CharacterFrameRightPaneHost = CreateFrame("Frame", "CharacterFrameRightPaneHost")
PaperDollSidebarTab2 = CreateFrame("Button", "PaperDollSidebarTab2")
PaperDollSidebarTab2:SetScript("OnClick", function() CHARACTER_TAB_OPEN = true end)
-- Blizzard's close button closes the window (and so the tab).
CharacterFrameCloseButton = CreateFrame("Button", "CharacterFrameCloseButton")
CharacterFrameCloseButton:SetScript("OnClick", function() CharacterFrame:Hide(); CHARACTER_TAB_OPEN = false end)

-- One frame of OnUpdate scripts, `elapsed` seconds long.
function Frame(elapsed)
    for _, f in ipairs(FRAMES) do
        if f.scripts.OnUpdate then f.scripts.OnUpdate(f, elapsed or 0.2) end
    end
end
function Widget:GetSize() return self.width or 300, self.height or 400 end
function Widget:GetRect() return 10, 20, 300, 400 end
function Widget:GetEffectiveAlpha() return 1 end
function Widget:UpdateScrollChildRect() self.childRectUpdates = (self.childRectUpdates or 0) + 1 end
-- Children: frames created with a parent are listed by GetChildren.
local createFrame = CreateFrame
function CreateFrame(kind, name, parent, ...)
    local frame = createFrame(kind, name, parent, ...)
    frame.parent = parent
    if parent then parent.children = parent.children or {}; table.insert(parent.children, frame) end
    return frame
end
function Widget:GetChildren() return table.unpack(self.children or {}) end
function Widget:GetDebugName() return self.name or "anonymous" end

-- Buttons: disabled ones ignore clicks, like the client's.
function Widget:Enable() self.disabled = false end
function Widget:Disable() self.disabled = true end
function Widget:IsEnabled() return not self.disabled end
-- Attributes; a secure "click" button clicks its clickbutton (between
-- PreClick and PostClick, as the client's SecureActionButtonTemplate does).
function Widget:SetAttribute(k, v) self.attributes = self.attributes or {}; self.attributes[k] = v end
function Widget:GetAttribute(k) return self.attributes and self.attributes[k] end
-- useOnKeyDown picks whether a secure button acts on the press (as here by
-- default) or the release.
function Widget:RegisterForClicks(...) self.clicks = { ... } end
function Widget:Click(button, down)
    if self.disabled then return end
    button = button or "LeftButton"
    if down == nil then down = true end
    if self.scripts.PreClick then self.scripts.PreClick(self, button, down) end
    if self:GetAttribute("type") == "click" and down == (self:GetAttribute("useOnKeyDown") ~= false) then
        local target = self:GetAttribute("clickbutton")
        if target then target:Click(button) end
    end
    if self.scripts.OnClick then self.scripts.OnClick(self, button, down) end
    if self.scripts.PostClick then self.scripts.PostClick(self, button, down) end
end
function Widget:DoubleClick() if self.scripts.OnDoubleClick then self.scripts.OnDoubleClick(self, "LeftButton") end end

-- Saving: the ignore-slot marks are shared state (IGNORE_MARKS); a set's own
-- ignored slots are SETS[i].ignored; SaveEquipmentSet records SAVED with the
-- marks it saw.
IGNORE_MARKS = {}
C_EquipmentSet.IsSlotIgnoredForSave = function(slot) return IGNORE_MARKS[slot] == true end
C_EquipmentSet.IgnoreSlotForSave = function(slot) IGNORE_MARKS[slot] = true end
C_EquipmentSet.UnignoreSlotForSave = function(slot) IGNORE_MARKS[slot] = nil end
C_EquipmentSet.GetIgnoredSlots = function(id)
    for _, s in ipairs(SETS) do if s.id == id then return s.ignored or {} end end
    return {}
end
C_EquipmentSet.SaveEquipmentSet = function(id)
    local marks = {}
    for slot in pairs(IGNORE_MARKS) do marks[#marks + 1] = slot end
    table.sort(marks)
    SAVED = { id = id, ignored = table.concat(marks, ",") }
end

-- Timers with a delay wait until NOW reaches them (NextFrame runs what's due).
C_Timer.After = function(delay, fn) NEXT_FRAME[#NEXT_FRAME + 1] = { due = NOW + (delay or 0), fn = fn } end
function NextFrame()
    local waiting = {}
    local due = NEXT_FRAME
    NEXT_FRAME = waiting
    for _, t in ipairs(due) do
        if type(t) == "function" then t()
        elseif t.due <= NOW then t.fn()
        else waiting[#waiting + 1] = t end
    end
end

-- Blizzard's gamepad cursor: where it rests (SMARTNAV_BUTTON), and the tab's
-- New Set button it can rest on.
PaperDollFrame.EquipmentManagerPane.NewSet = CreateFrame("Button")
SMARTNAV_BUTTON = nil
SmartNavigation = { GetCurrentButton = function() return SMARTNAV_BUTTON end }
-- Its chevron: a texture at 100..120 x 200..230, shown.
SmartNavigation.Pointer = { Icon = CreateFrame("Frame") }
SmartNavigation.Pointer.Icon.level = 3
SmartNavigation.Pointer.Icon.Cursor = SmartNavigation.Pointer.Icon:CreateTexture()
local cursorArt = SmartNavigation.Pointer.Icon.Cursor
cursorArt.shown = true
function cursorArt:GetLeft() return 100 end
function cursorArt:GetRight() return 120 end
function cursorArt:GetTop() return 230 end
function cursorArt:GetBottom() return 200 end

-- Textures remember their frame (regions) and atlas, for art checks.
function Widget:CreateTexture()
    local t = New("Texture")
    self.regions = self.regions or {}
    self.regions[#self.regions + 1] = t
    return t
end
function Widget:SetAtlas(atlas) self.atlas = atlas return true end

-- Icons: the gear worn, and the game's macro icon lists (names or file IDs).
GEAR_ICONS = { [1] = 1001, [5] = 1005 }
function GetInventoryItemTexture(_, slot) return GEAR_ICONS[slot] end
function GetLooseMacroIcons(t) for i = 1, 100 do t[#t + 1] = "spell_" .. i end end
function GetLooseMacroItemIcons(t) for i = 1, 50 do t[#t + 1] = 2000 + i end end
function GetMacroIcons() end
function GetMacroItemIcons() end

function UnitSex() return 2 end
function Widget:SetHitRectInsets(l, r, t, b) self.hitInsets = { l, r, t, b } end
function Widget:GetEffectiveScale() return 1 end
function GetPhysicalScreenSize() return 1920, 1080 end
function Widget:GetRegions() return table.unpack(self.regions or {}) end
function Widget:IsObjectType(t) return self.kind == t end
function Widget:GetAtlas() return self.atlas end
function Widget:GetTexture() return self.texture end
function Widget:GetTexCoord() return 0, 0, 0, 1, 1, 0, 1, 1 end
function Widget:GetVertexColor() return 1, 1, 1, 1 end
function Widget:GetBlendMode() return "BLEND" end
function Widget:GetDrawLayer() return "ARTWORK", 0 end

-- Bags: the combined bag window, its buttons standing for (bag, slot). A
-- set's `locations` are packed as the client packs them.
ITEM_INVENTORY_LOCATION_PLAYER, ITEM_INVENTORY_LOCATION_BAGS, ITEM_INVENTORY_LOCATION_BANK = 0x100000, 0x200000, 0x400000
function BagLocation(bag, slot) return 0x300000 + bag * 256 + slot end
function EquipmentManager_GetLocationData(location)
    local data = {}
    if location < 0 then return data end
    data.isPlayer = location & 0x100000 ~= 0
    data.isBags = location & 0x200000 ~= 0
    data.isBank = location & 0x400000 ~= 0
    data.slot = location & 0xFF
    if data.isBags then data.bag = ((location & 0xFFFFF) >> 8) + (data.isBank and 5 or 0) end
    return data
end
C_EquipmentSet.GetItemLocations = function(id)
    for _, s in ipairs(SETS) do if s.id == id then return s.locations end end
end
function BagButton(bag, slot)
    local button = CreateFrame("Button")
    button.Count = New("FontString")
    button.Count.shown = false
    function button:GetBagID() return bag end
    function button:GetID() return slot end
    function button:MoveTo(b, s) bag, slot = b, s end
    return button
end
ContainerFrameCombinedBags = CreateFrame("Frame", "ContainerFrameCombinedBags")
ContainerFrameCombinedBags.shown = false
ContainerFrameCombinedBags.Items = {}
function ContainerFrameCombinedBags:EnumerateValidItems() return ipairs(self.Items) end
-- The bank: bags 6 and up, its buttons listed from a pool (button first). The
-- panel stays shown inside the closed window (BANK_OPEN says which).
function BankLocation(bag, slot) return 0x600000 + (bag - 5) * 256 + slot end
function BankButton(bag, slot)
    local button = CreateFrame("Button")
    button.Count = New("FontString")
    button.Count.shown = false
    function button:GetBankTabID() return bag end
    function button:GetContainerSlotID() return slot end
    return button
end
BANK_OPEN = false
BankFrame = CreateFrame("Frame", "BankFrame")
BankFrame.BankPanel = CreateFrame("Frame")
BankFrame.BankPanel.pool = {}
function BankFrame.BankPanel:IsVisible() return BANK_OPEN end
function BankFrame.BankPanel:EnumerateValidItems() return pairs(self.pool) end

function Widget:HighlightText() self.highlighted = true end
