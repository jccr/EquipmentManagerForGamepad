# Equipment Manager for Gamepad

Blizzard's Equipment Manager made to work in WoW Forever with a Gamepad.

When trying to use the Character sheet's Equipment Manager with the Gamepad
UI... the tab stays empty.

**Problem:** You can create sets (with the mouse), but you can't switch them,
as they don't show up! (yet)  
**Solution:** This addon fully implements what Blizzard has not finished yet
as of the current Gamepad beta support.

- ❄️ Blizzard's look. Same equipment sets, icons and order, right in the
  Equipment Manager tab.
- 🎯 Gamepad controls. Pick a set with the D-pad. A equips, Y saves, X binds
  to your action bars.
- ✨ Create, edit, delete sets, icons included, with full gamepad controls.
- 🧩 It just works. Built right into the Character window, with no setup,
  commands, macros or minimap icon needed.

## Controls

| Button | In the set list |
| --- | --- |
| D-pad Up/Down | Pick a set |
| A | Equip |
| Y | Save what you're wearing (press again to confirm) |
| X | Bind to a gamepad action bar button |
| Hold View | Delete |
| B | Close, or back to the Character window |

The last card, **New Set**, opens the game's icon picker: D-pad browses,
LB/RB page, A picks an icon, Y creates (or saves) the set, B cancels.

From the right side of the Character window, Y jumps to the Equipment
Manager tab. The mouse works as usual.

## Outside the Character window

Bind **Show Equipment Manager** (Options → AddOns → Equipment Manager for
Gamepad), or use `/click EquipmentManagerForGamepadToggle`. The window
closes in combat.

## Development

Building, testing and releasing: see [DEVELOPMENT.md](DEVELOPMENT.md).
