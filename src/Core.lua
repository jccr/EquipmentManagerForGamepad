local _, ns = ...

-- ---------------------------------------------------------------------------
-- Gear Sets for Gamepad: shared basics
-- ---------------------------------------------------------------------------
-- With the gamepad UI on, the Character window's Equipment Manager tab shows
-- an empty list: the sets are saved, but there is nothing to focus, so none
-- can be equipped or bound. Blizzard's gamepad layer is Blizzard-only (hooking
-- it taints it), so instead of repairing that list this addon shows its own,
-- driven by the gamepad with GamepadKit's focus navigation: docked over the
-- empty one in that tab, or in a window of its own anywhere else.

ns.DISPLAY_NAME = "Gear Sets for Gamepad"

-- Saved per character in GearSetsForGamepadDB.
ns.defaults = {
    closeAfterEquip = true,
    dockInCharacter = true,
}

-- Settings from earlier versions, dropped on load. "enabled" came with the
-- template: the window only opens when asked, so there's nothing to turn off.
local OBSOLETE = { "enabled" }

-- In combat some answers come back as secret values: they can be passed to
-- the game but not read, compared or stored. Every lookup here treats them
-- as "can't tell".
local IsSecretValue = issecretvalue or function() return false end
ns.IsSecretValue = IsSecretValue

function ns.Readable(value)
    if value ~= nil and not IsSecretValue(value) then return value end
end

-- One of Blizzard's localized strings, or English when the client lacks it.
function ns.GameString(name, fallback)
    local value = rawget(_G, name)
    if type(value) == "string" and value ~= "" then return value end
    return fallback
end

-- The saved settings, or the defaults before ADDON_LOADED.
function ns.DB()
    return GearSetsForGamepadDB or ns.defaults
end

-- Fills in defaults for anything missing (tables copied). Migrations from
-- earlier versions go before the defaults.
function ns.LoadSettings()
    GearSetsForGamepadDB = GearSetsForGamepadDB or {}
    local db = GearSetsForGamepadDB
    for key, value in pairs(ns.defaults) do
        if db[key] == nil then
            db[key] = type(value) == "table" and CopyTable(value) or value
        end
    end
    for _, key in ipairs(OBSOLETE) do db[key] = nil end
end

-- Chat output. Never call it from Settings callbacks: chat written from
-- inside Blizzard's Settings code taints its gamepad navigation.
function ns.Print(text)
    print("|cff3fa9ff" .. ns.DISPLAY_NAME .. "|r: " .. text)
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
