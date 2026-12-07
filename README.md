# Equipment Manager for Gamepad

With the gamepad UI on, the Character window's Equipment Manager tab stays
empty: your sets are saved, but there's nothing to select, so you can't equip,
save or bind them. This addon lists them right in that tab, and in a window
of its own anywhere else. For World of Warcraft (WoW Forever client).

- **Laid out like the game's own.** The Equipment Manager's set cards, with
  the same icons and order. A tick marks the set you're wearing, and a red
  name means some of its items aren't in your bags or bank.
- **Face buttons act on the set you're on.** D-pad Up/Down picks a set, and
  the footer shows what each button does:
  - **A** equips it.
  - **Y** saves it. Changed a piece with the slot flyouts? Press Y, read
    the question, and press Y again within 5 seconds: the set now holds
    what you're wearing. Moving to another set cancels it. Slots the set
    ignores (a shirt, a tabard) stay ignored.
  - **X** binds it to the gamepad action bars: press the button combination
    you want, the same way Blizzard's "Bind to Action Bar" works. In the
    Character window, the window closes first so LB/RB page the bars.
  - **Hold View** for a second deletes it. A ring fills while you hold.
  - **B** closes, or goes back to the Character window.
- **In the Equipment Manager tab.** Open the tab with the gamepad and your
  sets fill it, ready for the D-pad. Left or B goes back to the Character
  window, and so do Up from the first set and Down from the last card. To
  come back, press your Show Equipment Manager key or click a set. From
  the right side of the Character window, Y jumps to the tab. LB/RB switch
  tabs as usual, and the panel goes with the tab.
- **New Set.** The last card opens the game's New Set window. There, the
  D-pad browses every icon (LB/RB page, the right stick scrolls), A picks
  one, Y creates the set and B cancels. Leave the name empty and it's named
  after your class. Editing a set works the same way, with Y saving.
- **Mouse works too.** Click a set to select it, double-click to equip it,
  drag it to an action bar, or click New Set.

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
