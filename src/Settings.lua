local _, ns = ...

-- ---------------------------------------------------------------------------
-- Options > AddOns > Equipment Manager for Gamepad
-- ---------------------------------------------------------------------------
-- Blizzard's own Settings controls (native look, gamepad navigation), and
-- only checkboxes and sliders: pressing A on a Settings dropdown taints the
-- gamepad layer. Nothing here prints to chat either: chat written from inside
-- Blizzard's Settings code taints fields its gamepad navigation reads.
local GameString = ns.GameString

local category

-- Registered once the saved variables exist (ADDON_LOADED).
function ns.RegisterOptions()
    if category then return end
    if not (Settings and Settings.RegisterVerticalLayoutCategory and Settings.RegisterProxySetting
        and Settings.RegisterAddOnCategory) then
        return
    end
    local layout
    category, layout = Settings.RegisterVerticalLayoutCategory(ns.DISPLAY_NAME)
    local VarType = Settings.VarType

    -- A setting kept under ns.DB()[key]. A change shows at once in bags that
    -- are open.
    local function Register(key, varType, name)
        return Settings.RegisterProxySetting(category, "EQUIPMENTMANAGERFORGAMEPAD_" .. key, varType, name,
            ns.defaults[key],
            function() return ns.DB()[key] end,
            function(value)
                ns.DB()[key] = value
                ns.RefreshBagIcons()
            end)
    end

    local function Slider(key, name)
        local range = ns.ranges[key]
        local options = Settings.CreateSliderOptions(range[1], range[2], 1)
        -- Without a formatter the slider shows no number. Given no function,
        -- Blizzard's shows the plain value.
        if MinimalSliderWithSteppersMixin then
            options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right)
        end
        Settings.CreateSlider(category, Register(key, VarType.Number, name), options)
    end

    -- The game has no sentence for what these do, so there are no tooltips
    -- (they'd be English in every language). The header says it instead, with
    -- the game's "Equipment Sets: %s": "Equipment Sets: Icon".
    if CreateSettingsListSectionHeaderInitializer then
        layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(
            GameString("EQUIPMENT_SETS", "Equipment Sets: %s"):format(GameString("EMBLEM_SYMBOL", "Icon"))))
    end
    Settings.CreateCheckbox(category,
        Register("bagIcons", VarType.Boolean, GameString("HUD_EDIT_MODE_BAGS_LABEL", "Bags")))
    Settings.CreateCheckbox(category,
        Register("bankIcons", VarType.Boolean, GameString("BANK", "Bank")))
    Slider("maxIcons", GameString("HUD_EDIT_MODE_SETTING_ACTION_BAR_NUM_ICONS", "# of Icons"))
    Slider("iconSize", GameString("HUD_EDIT_MODE_SETTING_ACTION_BAR_ICON_SIZE", "Icon Size"))

    Settings.RegisterAddOnCategory(category)
end
