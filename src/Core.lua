local _, ns = ...

-- ---------------------------------------------------------------------------
-- Equipment Manager for Gamepad: shared basics
-- ---------------------------------------------------------------------------
-- With the gamepad UI on, the Character window's Equipment Manager tab shows
-- an empty list: the sets are saved, but there is nothing to focus, so none
-- can be equipped or bound. Blizzard's gamepad layer is Blizzard-only (hooking
-- it taints it), so instead of repairing that list this addon shows its own,
-- driven by the gamepad with GamepadKit's focus navigation, docked over the
-- empty one in that tab. It has no key binding or window of its own: it shows
-- up where the game's list should be. Its few settings are on a page in
-- Options > AddOns (Settings.lua).

ns.DISPLAY_NAME = "Equipment Manager for Gamepad"

-- In combat some answers come back as secret values: they can be passed to
-- the game but not read, compared or stored. Every lookup here treats them
-- as "can't tell".
local IsSecretValue = issecretvalue or function() return false end
ns.IsSecretValue = IsSecretValue

function ns.Readable(value)
    if value ~= nil and not IsSecretValue(value) then return value end
end

-- One of Blizzard's localized strings, or English when the client lacks it.
-- All the addon's text comes from here, so it follows the game's language.
-- Before using a name, check that the client has it: the GlobalStrings table
-- on wago.tools, for this build (flag 1: in the game, not just the login
-- screens). Names that don't exist fall back to English without an error.
-- test/fullload.js lists the ones that were checked.
function ns.GameString(name, fallback)
    local value = rawget(_G, name)
    if type(value) == "string" and value ~= "" then return value end
    return fallback
end

-- ---------------------------------------------------------------------------
-- Saved settings
-- ---------------------------------------------------------------------------
-- One set of choices for all characters: they're about how the bags look, not
-- about a character's gear.
ns.defaults = {
    bagIcons = true,  -- set icons on items in the bags
    bankIcons = true, -- and in the bank
    maxIcons = 2,     -- icons on an item that's in several sets
    iconSize = 12,
}
-- What the numbers may be. Two icons of 16 just fit across an item button
-- (a third goes above the first).
ns.ranges = { maxIcons = { 1, 3 }, iconSize = { 8, 16 } }

-- Until the saved settings have loaded, the defaults.
function ns.DB() return EquipmentManagerForGamepadDB or ns.defaults end

-- Fills in what's missing, and replaces what can't be used, such as a number
-- saved by a version with another range.
function ns.LoadSettings()
    if type(EquipmentManagerForGamepadDB) ~= "table" then EquipmentManagerForGamepadDB = {} end
    local db = EquipmentManagerForGamepadDB
    for key, default in pairs(ns.defaults) do
        local value, range = db[key], ns.ranges[key]
        if type(value) ~= type(default) or (range and (value < range[1] or value > range[2])) then
            db[key] = default
        end
    end
end

-- Short messages in the middle of the screen, like the game's own.
function ns.Message(text, isError)
    if not (UIErrorsFrame and text) then return end
    local color = isError and RED_FONT_COLOR or YELLOW_FONT_COLOR
    if color and color.GetRGB then
        UIErrorsFrame:AddMessage(text, color:GetRGB())
    else
        UIErrorsFrame:AddMessage(text, 1, isError and 0.1 or 1, 0.1)
    end
end
