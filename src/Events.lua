local addonName, ns = ...

-- ---------------------------------------------------------------------------
-- Game events
-- ---------------------------------------------------------------------------

-- Redraws the list while it's shown (it fills itself when it opens), and the
-- set icons in the bags.
function ns.Refresh()
    ns.RefreshBagIcons()
    ns.RefreshDocked()
end

-- Errors from updates go to ns.lastError instead of an error popup.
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

-- The saved settings exist from here on.
function on.ADDON_LOADED(name)
    if name ~= addonName then return end
    ns.LoadSettings()
    ns.RegisterOptions()
    ns.RefreshBagIcons()
end

-- Sets saved, renamed or deleted; a swap done; gear moved (the tick, and the
-- red name for missing items).
on.EQUIPMENT_SETS_CHANGED = QueueRefresh
on.EQUIPMENT_SWAP_FINISHED = QueueRefresh
on.PLAYER_EQUIPMENT_CHANGED = QueueRefresh
on.BAG_UPDATE = QueueRefresh
on.PLAYERBANKSLOTS_CHANGED = QueueRefresh

local events = CreateFrame("Frame")
for event in pairs(on) do
    -- A client without one of these events refuses to register it.
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event, ...) on[event](...) end)

