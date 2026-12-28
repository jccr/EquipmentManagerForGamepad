# Equipment Manager for Gamepad

[![CurseForge downloads](https://cf.way2muchnoise.eu/full_1860323_downloads.svg)](https://www.curseforge.com/projects/1860323)

<img src="docs/images/logo.png" alt="Equipment Manager for Gamepad logo" width="160">

Blizzard's Equipment Manager made to work in WoW Forever with a Gamepad.

![Your equipment sets in the Character window's Equipment Manager tab, with the gamepad on them](docs/images/1-equipment-manager-gamepad-focused.jpg)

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
- 🎒 Your sets' icons on their items in your bags and bank.

> [!TIP]
> Playing as a Shaman? I made the Totem Bar work for the gamepad too:
> [Totem Bar for Gamepad](https://github.com/jccr/TotemBarForGamepad)

## Controls

| Button | In the set list |
| --- | --- |
| D-pad Up/Down | Pick a set |
| A | Equip |
| Y | Save what you're wearing (asks first) |
| X | Bind to a gamepad action bar button |
| View | More: change the name and icon, or delete |
| B | Back to the Character window |

The last card, **New Set**, opens the game's icon picker: D-pad browses,
LB/RB page, A picks an icon, Y creates (or saves) the set, B cancels.

![Creating a new set and picking its icon with the gamepad](docs/images/2-create-new-set-with-gamepad.jpg)

![X binds a set to a gamepad action bar button](docs/images/3-bind-set-to-gamepad-actionbars.jpg)

From the right side of the Character window, Y jumps to the Equipment
Manager tab.

![Y Equipment Manager, shown under the Character window's right side](docs/images/4-y-shortcut-to-equipment-manager.jpg)

The mouse works as usual.

## Options

In **Options > AddOns > Equipment Manager for Gamepad**, choose how the set
icons on your items look:

| Option | What it does |
| --- | --- |
| Bags | Show them in your bags |
| Bank | Show them in your bank |
| # of Icons | Up to three on an item that's in several sets (two at first) |
| Icon Size | How big they are |

They apply to all your characters.

## Development

Building, testing and releasing: see [DEVELOPMENT.md](DEVELOPMENT.md).
