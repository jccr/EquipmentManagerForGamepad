# Gear Sets for Gamepad

With the gamepad UI on, the Character window's Equipment Manager tab stays
empty: your sets are saved, but there's nothing to select, so you can't equip,
save or bind them. This addon shows them in a panel beside the Character
window while that tab is open, and in a window of its own anywhere else. For
World of Warcraft (WoW Forever client).

- **Laid out like the game's own.** Set cards with Equip and Save under them,
  as the Equipment Manager shows them with a mouse. Same icons and order. A
  tick marks the set you're wearing, and a red name means some of its items
  aren't in your bags or bank.
- **Face buttons act on the set you're on.** D-pad Up/Down picks a set, and
  the legend at the bottom shows what each button does:
  - **A** equips it.
  - **Y** saves it. Changed a piece with the slot flyouts? Press Y twice:
    the set now holds what you're wearing. Slots the set ignores (a shirt,
    a tabard) stay ignored.
  - **X** binds it to the gamepad action bars (while they're shown): press
    the button combination you want, the same way Blizzard's "Bind to
    Action Bar" works.
  - **B** closes, or goes back to the Character window.
- **Beside the Character window.** Open the Equipment Manager tab with the
  gamepad and your sets appear next to it, ready for the D-pad. D-pad Left
  from a set, or B, goes back to the Character window, and your Show Gear
  Sets key comes back to the list. LB/RB switch tabs as usual, and the panel
  goes with the tab. New Set in the tab is still the game's own.
- **Mouse works too.** Click a set to pick it, then Equip, Save or Bind
  below. Double-click equips, and you can drag a set to an action bar.

## Opening it

With the Character window's Equipment Manager tab open, it's already there.
Anywhere else:

- Bind **Show Gear Sets** in Options → AddOns → Gear Sets for Gamepad (or
  Key Bindings → AddOns). A gamepad button combination works.
- Or put a macro with `/click GearSetsForGamepadToggle` on an action bar.
- Or type `/gearsets`.

The gamepad can choose sets out of combat only. Entering combat closes the
window, and the panel beside the Character window lets go of the gamepad.

Settings are in Options → AddOns → Gear Sets for Gamepad. Type
`/gearsets status` if something looks wrong.

## Development

Building, testing and releasing: see [DEVELOPMENT.md](DEVELOPMENT.md).
