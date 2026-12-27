local _, ns = ...

-- ---------------------------------------------------------------------------
-- Equipment sets: listing them, equipping one, binding one to a gamepad bar
-- ---------------------------------------------------------------------------
-- Everything goes through C_EquipmentSet, the same calls Blizzard's
-- Equipment Manager makes (Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua,
-- Blizzard_FrameXML/Mainline/EquipmentManager.lua). None of them is marked
-- protected in the API docs, so addon code may call them out of combat.
local Readable = ns.Readable
local QUESTION_MARK = 134400

local function Api(name)
    return C_EquipmentSet and C_EquipmentSet[name]
end

-- pcall that hands back only the first answer, nil when the call failed.
local function Ask(fn, ...)
    if not fn then return nil end
    local ok, value = pcall(fn, ...)
    if ok then return value end
end

-- One set's details, or nil when the game won't say (or says in secret).
local function SetInfo(setID)
    local fn = Api("GetEquipmentSetInfo")
    if not fn then return nil end
    local ok, name, icon, _, isEquipped, numItems, numEquipped, _, numLost = pcall(fn, setID)
    name = ok and Readable(name)
    if not name then return nil end
    return {
        id = setID,
        name = name,
        icon = Readable(icon) or QUESTION_MARK,
        isEquipped = Readable(isEquipped) == true,
        numItems = Readable(numItems) or 0,
        numEquipped = Readable(numEquipped) or 0,
        -- Items the set names that are in neither the bags nor the bank.
        numLost = Readable(numLost) or 0,
        hasSpec = Readable(Ask(Api("GetEquipmentSetAssignedSpec"), setID)) ~= nil,
    }
end

-- The sets in Blizzard's order: those assigned to a specialization first,
-- then the rest, each group as the game lists them (SortEquipmentSetIDs).
function ns.GetSets()
    local sets = {}
    local ids = Ask(Api("GetEquipmentSetIDs"))
    if type(ids) ~= "table" or not Readable(ids) then return sets end
    local rest = {}
    for _, id in ipairs(ids) do
        local info = Readable(id) and SetInfo(id)
        if info then
            if info.hasSpec then sets[#sets + 1] = info else rest[#rest + 1] = info end
        end
    end
    for _, info in ipairs(rest) do sets[#sets + 1] = info end
    return sets
end

-- Equips a set, with Blizzard's own checks first (EquipmentManager_EquipSet):
-- a set with a locked item, or a cast in progress, gets the game's "can't do
-- that" message instead of a half-done swap.
function ns.EquipSet(set)
    if not (set and Api("UseEquipmentSet")) then return false end
    local locked = Readable(Ask(Api("EquipmentSetContainsLockedItems"), set.id)) == true
    local casting = UnitCastingInfo and Readable((UnitCastingInfo("player"))) ~= nil
    if locked or casting then
        ns.Message(ns.GameString("ERR_CLIENT_LOCKED_OUT", "You can't do that right now."), true)
        return false
    end
    local ok, err = pcall(C_EquipmentSet.UseEquipmentSet, set.id)
    if not ok then
        ns.lastError = tostring(err)
        return false
    end
    return true
end

-- Overwrites a set with the gear you're wearing (after the flyouts changed
-- it), as Blizzard's Save does: CONFIRM_SAVE_EQUIPMENT_SET's OnAccept calls
-- SaveEquipmentSet with the set's ignored slots marked first
-- (PaperDollFrame_IgnoreSlotsForSet), so a set that leaves the shirt or
-- tabard alone keeps leaving them alone. The marks are shared with
-- Blizzard's pane, so whatever was marked before is put back afterwards.
local FIRST_SLOT, LAST_SLOT = 1, 19

function ns.SaveSet(set)
    ns.lastError = nil
    if InCombatLockdown() then return false end
    if not (set and Api("SaveEquipmentSet")) then
        ns.lastError = "the game's SaveEquipmentSet is missing"
        return false
    end
    local before = {}
    for slot = FIRST_SLOT, LAST_SLOT do
        before[slot] = Readable(Ask(Api("IsSlotIgnoredForSave"), slot)) == true
    end
    local function Mark(ignored)
        for slot = FIRST_SLOT, LAST_SLOT do
            local fn = ignored[slot] and Api("IgnoreSlotForSave") or Api("UnignoreSlotForSave")
            if fn then pcall(fn, slot) end
        end
    end
    local ignored = Ask(Api("GetIgnoredSlots"), set.id)
    local marks = {}
    if type(ignored) == "table" and Readable(ignored) then
        for slot, isIgnored in pairs(ignored) do marks[slot] = Readable(isIgnored) == true end
    end
    Mark(marks)
    local ok, err = pcall(C_EquipmentSet.SaveEquipmentSet, set.id)
    Mark(before)
    if not ok then
        ns.lastError = tostring(err)
        return false
    end
    return true
end

-- Deletes a set (out of combat). Returns true when the game took it.
function ns.DeleteSet(set)
    ns.lastError = nil
    if InCombatLockdown() then return false end
    if not (set and Api("DeleteEquipmentSet")) then
        ns.lastError = "the game's DeleteEquipmentSet is missing"
        return false
    end
    local ok, err = pcall(C_EquipmentSet.DeleteEquipmentSet, set.id)
    if not ok then
        ns.lastError = tostring(err)
        return false
    end
    return true
end

-- One of Blizzard's questions about a set ("... %s?"), with its name in it.
function ns.SetQuestion(name, fallback, set)
    local question = ns.GameString(name, fallback)
    local ok, text = pcall(string.format, question, set.name)
    return ok and text or question
end

-- A set couldn't be saved or deleted. The details stay in ns.lastError: they
-- come from the game in English.
function ns.SetFailed(set)
    ns.Message(set.name .. ": " .. ns.GameString("ERR_INTERNAL_ERROR", "Internal Error"), true)
end

-- Puts a set on the mouse cursor, to drop on an action bar.
function ns.PickupSet(set)
    if InCombatLockdown() or not (set and Api("PickupEquipmentSet")) then return end
    pcall(C_EquipmentSet.PickupEquipmentSet, set.id)
end

-- ---------------------------------------------------------------------------
-- Bind to a gamepad action bar
-- ---------------------------------------------------------------------------
-- Blizzard's gamepad Equipment Manager has a "Bind Set" action, but it hangs
-- off the set list that stays empty. This does the same with GamepadKit's
-- look-alike of Blizzard's bind prompt: it hands back the gamepad bar slot
-- for the pressed combination, and the set is placed there like a drag and
-- drop (PickupEquipmentSet, then PlaceAction, out of combat).
local prompt

function ns.CanBindToGamepadBar()
    return ns.GamepadKit.UsingGamepadBar() and PlaceAction ~= nil
end

-- onDone(bound) runs when the prompt closes either way. Returns false when
-- the prompt couldn't open.
function ns.BindSet(set, onDone)
    local function Done(bound) if onDone then onDone(bound) end end
    if InCombatLockdown() or not set or not ns.CanBindToGamepadBar() then return false end
    prompt = prompt or ns.GamepadKit.CreateBindPrompt("EquipmentManagerForGamepadBindPrompt")
    return prompt:Open({
        label = set.name,
        icon = set.icon,
        onBind = function(slot, combo)
            if InCombatLockdown() then return Done(false) end
            ClearCursor()
            ns.PickupSet(set)
            PlaceAction(slot)
            ClearCursor()
            -- An equipment set on a bar reads back as "equipmentset" (retail's
            -- type name; not yet seen on this client).
            local kind = Readable((GetActionInfo(slot)))
            local bound = kind == "equipmentset"
            if bound then
                ns.Message(set.name .. ": " .. combo)
            else
                ns.Message(ns.GameString("GAMEPAD_BIND_FAILURE_GENERIC_FAIL", "Failed to bind action to gamepad slot."), true)
            end
            Done(bound)
        end,
        onCancel = function() Done(false) end,
    })
end
