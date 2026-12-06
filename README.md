# Equipment Manager for Gamepad

With the gamepad UI on, the Character window's Equipment Manager tab stays
empty: your sets are saved, but there's nothing to select, so you can't equip,
save or bind them. This addon lists them right in that tab, and in a window
of its own anywhere else. For World of Warcraft (WoW Forever client).

- **Laid out like the game's own.** The Equipment Manager's set cards, with
  the same icons and order. A
  tick marks the set you're wearing, and a red name means some of its items
  aren't in your bags or bank.
- **Face buttons act on the set you're on.** D-pad Up/Down picks a set, and
  the legend at the bottom shows what each button does:
  - **A** equips it.
  - **Y** saves it. Changed a piece with the slot flyouts? Press Y, read
    the question, and press Y again within 5 seconds: the set now holds what you're wearing.
    Moving to another set cancels it. Slots the set ignores (a shirt,
    a tabard) stay ignored.
  - **X** binds it to the gamepad action bars (while they're shown): press
    the button combination you want, the same way Blizzard's "Bind to
    Action Bar" works.
  - **B** closes, or goes back to the Character window.
- **In the Equipment Manager tab.** Open the tab with the gamepad and your
  sets fill it, ready for the D-pad. Moving off the list (Left, Up from
  the first set, Down from the last) or B goes back to the Character
  window. To come back, press D-pad Up from New Set (the game's own button,
  under the list), click a set, or press your Show Equipment Manager key. LB/RB
  switch tabs as usual, and the panel goes with the tab.
- **Mouse works too.** Double-click a set to equip it, or drag it to an
  action bar.

## Opening it

With the Character window's Equipment Manager tab open, it's already there.
Anywhere else:

- Bind **Show Equipment Manager** in Options → AddOns → Equipment Manager
  for Gamepad (or Key Bindings → AddOns). A gamepad button combination
  works.
- Or put a macro with `/click EquipmentManagerForGamepadToggle` on an
  action bar.
- Or press Open in Options → AddOns → Equipment Manager for Gamepad.

The gamepad can choose sets out of combat only. Entering combat closes the
window, and the list in the Character window lets go of the gamepad.

Settings are in Options → AddOns → Equipment Manager for Gamepad.

## Development

Building, testing and releasing: see [DEVELOPMENT.md](DEVELOPMENT.md).
