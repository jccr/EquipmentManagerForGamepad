local _, ns = ...

-- ---------------------------------------------------------------------------
-- Options > AddOns > Gear Sets for Gamepad
-- ---------------------------------------------------------------------------
-- Blizzard's own Settings controls (native look, gamepad navigation).
-- Nothing here prints to chat: chat written from inside Blizzard's Settings
-- code taints fields its gamepad navigation reads.

-- Key Bindings > AddOns (Bindings.xml).
ns.TOGGLE_BINDING = "CLICK GearSetsForGamepadToggle:LeftButton"
_G.BINDING_HEADER_GEARSETSFORGAMEPAD = ns.DISPLAY_NAME
_G["BINDING_NAME_" .. ns.TOGGLE_BINDING] = "Show Gear Sets"

local category

-- Registered once GearSetsForGamepadDB exists (ADDON_LOADED).
function ns.RegisterOptions()
    if category then return end
    if not (Settings and Settings.RegisterVerticalLayoutCategory and Settings.RegisterProxySetting
        and Settings.RegisterAddOnCategory) then
        return
    end
    local layout
    category, layout = Settings.RegisterVerticalLayoutCategory(ns.DISPLAY_NAME)
    local VarType = Settings.VarType

    local function Header(text, tooltip)
        if CreateSettingsListSectionHeaderInitializer then
            layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text, tooltip))
        end
    end

    -- A setting backed by GearSetsForGamepadDB[key]; set(value) runs after saving.
    local function Register(key, varType, name, set)
        return Settings.RegisterProxySetting(category, "GEARSETSFORGAMEPAD_" .. key, varType, name, ns.defaults[key],
            function() local value = ns.DB()[key] if value == nil then return ns.defaults[key] end return value end,
            function(value)
                if not GearSetsForGamepadDB then return end
                GearSetsForGamepadDB[key] = value
                if set then set(value) end
            end)
    end

    Header("Gear Sets")
    if CreateSettingsButtonInitializer then
        layout:AddInitializer(CreateSettingsButtonInitializer("Gear Sets", "Open", function()
            ns.ShowWindow()
        end, "Your saved equipment sets: equip one, or bind it to a gamepad action bar button.", true))
    end
    Settings.CreateCheckbox(category, Register("dockInCharacter", VarType.Boolean, "Show in Character Window",
        ns.ApplyDockSetting),
        "With the gamepad UI on, show your sets in the Character window's Equipment Manager tab, where the"
        .. " game's own list stays empty. D-pad Left or B goes back to the Character window, and your Show Gear"
        .. " Sets key comes back to the list.")
    Settings.CreateCheckbox(category, Register("closeAfterEquip", VarType.Boolean, "Close After Equipping"),
        "Close the Gear Sets window as soon as you pick a set. Turn it off to keep it open and watch the tick"
        .. " move. The list in the Character window always stays.")

    -- The game's own key binding row (also under Key Bindings > AddOns).
    -- A gamepad button combination works here too.
    if CreateKeybindingEntryInitializer and GetNumBindings and GetBinding then
        Header("Key Bindings")
        for index = 1, GetNumBindings() do
            if GetBinding(index) == ns.TOGGLE_BINDING then
                layout:AddInitializer(CreateKeybindingEntryInitializer(index, true))
                break
            end
        end
    end

    Settings.RegisterAddOnCategory(category)
end

function ns.OpenSettings()
    if category and not InCombatLockdown() then Settings.OpenToCategory(category:GetID()) end
end
