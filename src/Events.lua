local addonName, ns = ...

-- ---------------------------------------------------------------------------
-- Game events and /gearsets
-- ---------------------------------------------------------------------------

-- Redraws the lists that are open (each fills itself when it opens).
function ns.Refresh()
    ns.RefreshWindow()
    ns.RefreshDocked()
end

-- Errors from updates (shown by /gearsets status instead of an error popup).
local function SafeRefresh()
    local ok, err = pcall(ns.Refresh)
    if not ok then ns.lastError = tostring(err) end
end

-- One refresh per frame, however many events asked for it: a set swap
-- fires PLAYER_EQUIPMENT_CHANGED and BAG_UPDATE once per item.
local queued = false
local function QueueRefresh()
    if queued then return end
    queued = true
    C_Timer.After(0, function()
        queued = false
        SafeRefresh()
    end)
end
ns.QueueRefresh = QueueRefresh

-- One handler per event; the frame registers every event listed here.
local on = {}

function on.ADDON_LOADED(name)
    if name ~= addonName then return end
    ns.LoadSettings()
    ns.RegisterOptions()
end

-- Sets saved, renamed or deleted; a swap done; gear moved (the tick, and the
-- red name for missing items).
on.EQUIPMENT_SETS_CHANGED = QueueRefresh
on.EQUIPMENT_SWAP_FINISHED = QueueRefresh
on.PLAYER_EQUIPMENT_CHANGED = QueueRefresh
on.BAG_UPDATE = QueueRefresh
-- The docked list's hint shows the Show Gear Sets key.
on.UPDATE_BINDINGS = function() ns.UpdateDockedHint() end

local events = CreateFrame("Frame")
for event in pairs(on) do
    -- A client without one of these events refuses to register it.
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event, ...) on[event](...) end)

-- ---------------------------------------------------------------------------
-- Slash commands
-- ---------------------------------------------------------------------------
local function YesNo(value) return value and "yes" or "no" end

function ns.StatusLines()
    local api = C_EquipmentSet and C_EquipmentSet.GetEquipmentSetIDs
    local canUse = C_EquipmentSet and C_EquipmentSet.CanUseEquipmentSets
        and ns.Readable(select(2, pcall(C_EquipmentSet.CanUseEquipmentSets)))
    local sets = api and ns.GetSets() or {}
    local names = {}
    for _, set in ipairs(sets) do
        names[#names + 1] = set.name .. (set.isEquipped and " (worn)" or "") .. (set.numLost > 0 and " (missing items)" or "")
    end
    local key = GetBindingKey and GetBindingKey(ns.TOGGLE_BINDING)
    local lines = {
        "Equipment sets: " .. (api and (#sets .. " saved" .. (#names > 0 and (": " .. table.concat(names, ", ")) or ""))
            or "the game's equipment set API is missing"),
        "Can use equipment sets: " .. tostring(canUse),
        "Gamepad connected: " .. YesNo(ns.GamepadKit.IsGamepadActive())
            .. ", gamepad action bars: " .. YesNo(ns.GamepadKit.UsingGamepadBar())
            .. " (X binds a set while they show)",
        "In the Character window: " .. ns.DockedState()
            .. (ns.DB().dockInCharacter and "" or " (turned off in Options)"),
        ns.DockedDiagnostics(),
        "Show Gear Sets key: " .. (key and (GetBindingText and GetBindingText(key) or key) or "not bound"),
    }
    if ns.lastEquipped then lines[#lines + 1] = "Last equipped: " .. ns.lastEquipped end
    if ns.lastSaved then lines[#lines + 1] = "Last saved: " .. ns.lastSaved end
    if ns.lastBind then lines[#lines + 1] = "Last bind: " .. ns.lastBind end
    if ns.lastError then lines[#lines + 1] = "Last error: " .. ns.lastError end
    return lines
end

local commands = {
    [""] = function() ns.ToggleWindow() end,
    show = function() ns.ShowWindow() end,
    status = function() for _, line in ipairs(ns.StatusLines()) do ns.Print(line) end end,
    -- Where each layer of the lists is drawn (for layout problems).
    debug = function() for _, line in ipairs(ns.DockedDebugLines()) do ns.Print(line) end end,
    options = function() ns.OpenSettings() end,
}

SLASH_GEARSETSFORGAMEPAD1 = "/gearsets"
SlashCmdList.GEARSETSFORGAMEPAD = function(input)
    local command = commands[strtrim(input or ""):lower()]
    if command then
        command()
    else
        ns.Print("/gearsets (open or close the list) | status | options")
    end
end
