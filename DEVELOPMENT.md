# Developing Equipment Manager for Gamepad

## Repo layout

```
src/        the addon, exactly as it's installed (TOC and Lua)
  GamepadKit/    embedded library, copied unchanged from TotemBarForGamepad
                 (fix bugs there and copy them back)
  Core.lua       secret-value, string and message helpers
  GearSets.lua   reading, equipping and binding sets (C_EquipmentSet)
  SetList.lua    the set list (cards, gamepad navigation)
  Docked.lua     the list in the Character window's Equipment Manager tab
  MoreMenu.lua   View's menu on a set: name and icon, delete
  Popup.lua      gamepad controls for Blizzard's New Set / Edit popup
  BagIcons.lua   a set's icon on the bag and bank items that belong to it
  Events.lua     game events
test/       offline test suite
Justfile    test and build recipes
CHANGELOG.md  what changed in each version
.github/    the release workflow
```

## Building

Requirements: [just](https://github.com/casey/just) and Node.js.

- macOS: `brew install just`.
- Windows: `winget install Casey.Just` and Node.js, plus
  [Git for Windows](https://gitforwindows.org/): just runs the recipes in its
  Git Bash `sh` (`C:/Program Files/Git/bin/sh.exe`, set at the top of the
  Justfile), so they work from PowerShell too.

```sh
just test     # run the offline test suite against src/
just build    # test, then install src/ into the game's AddOns folder
```

`just build` mirrors `src/` into the game's AddOns folder as `EquipmentManagerForGamepad`
(`rsync` on macOS, `robocopy /MIR` on Windows). The AddOns folder is:

- macOS: `/Applications/World of Warcraft/_forever_/Interface/AddOns`
- Windows: `D:/Games/World of Warcraft/_forever_/Interface/AddOns`

Set `WOW_ADDONS` to use another folder. If any test fails, nothing is copied.
The first install needs a game restart. After that, `/reload` is enough.
The addon has no settings, key binding or saved variables: it shows up on
the Equipment Manager tab whenever the gamepad UI is on.

Edit the code in `src/` only. The installed copy is overwritten on every build.

## How it works

**Why Blizzard's list is empty.** Forever runs Blizzard's Camelot paperdoll
(`Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua`). In gamepad mode the
Equipment Manager pane reflows its scroll box and gives each set button to
Blizzard's smart navigation. The "New Set" entry and its gamepad actions are
commented out there with `FIXME ADD SUPPORT`. The set list itself comes up
empty in game. We haven't traced the exact cause, and it doesn't matter
here: addons can't join or hook Blizzard's gamepad focus system without
tainting it (see the skill's client.md), so this addon doesn't touch that
pane at all.

**On the Equipment Manager tab** (`Docked.lua`). A 0.1 s watcher on our
own frame reads `PaperDollFrame.EquipmentManagerPane:IsVisible()` and
`InputUtil.IsGamepadUIEnabled()`, and shows a DIALOG-strata panel over the
whole pane, Blizzard's New Set button included. Our list ends with its own
New Set card. A on it, or a mouse click, goes to a secure button that
clicks Blizzard's New Set, so the game runs it untainted. Blizzard's cursor
can still rest on the covered button: then the list takes the gamepad, and
a TOOLTIP-strata patch hides Blizzard's chevron by redrawing what lies
under it (see the comments in `Docked.lua`). The footer legend takes the
place of the Character window's own. Nothing of Blizzard's is hooked or
changed.

**Blizzard's New Set / Edit popup** (`Popup.lua`) has no gamepad support in
this client. While it's open, our own icon grid covers Blizzard's (its
icons read through the popup's `GetNumIcons`/`GetIconByIndex`). Y closes
the popup through a secure click on its Cancel button, then creates or
edits the set with `C_EquipmentSet`.

**Saving** asks with Blizzard's own dialog. Y goes to a secure button
(`saveSet` in `Docked.lua`): the press clicks the set in Blizzard's unseen
list, the release clicks Blizzard's Save. Blizzard's Save is off for the
worn set, so it's turned on for that click. Its list may have no button for
the last sets: then our copy of the dialog asks (`ns.OpenConfirm` in `MoreMenu.lua`) and `ns.SaveSet` saves.

**The More menu** (`MoreMenu.lua`). View on a set opens our own menu, drawn
with the art and sizes of Blizzard's context menu: opening a real one from
addon code taints the gamepad layer. Its rows are secure buttons.
"Delete" clicks the hidden `DeleteButton` of that set in Blizzard's list, so
Blizzard's own dialog asks. When its list has no button for the set
(it only builds those that fit), a look-alike dialog asks. "Change
Name/Icon" clicks Blizzard's New Set, since Edit can't be opened from
outside, and `Popup.lua` treats the window as editing the set. Our own name
box covers Blizzard's meanwhile, because Enter in Blizzard's would create a
new set.

It started out drawn over the empty list inside the tab. In game
(2026-12-05) that panel, in the window's MEDIUM strata, drew nothing but
the chevron (TOOLTIP strata). That held even at level 521, above every frame
in the window (highest 511), while the same list drew fine in the
DIALOG-strata window. Blizzard's list itself is `0x352` in gamepad mode
(`InitializeGamepad` re-anchors it with one point and a height), which is
why the game shows no sets there.

Blizzard's gamepad UI drives the Character window with priority override
bindings on UIParent (`Blizzard_GamepadSharedUtility/InputBindingStack`).
Ours, on our own frame, win while it's open (verified in game 2026-12-05).
So focus is managed explicitly. The panel's `focus` child is the FocusNav
window, and shown means we hold the D-pad and face buttons. It shows when
the tab opens (if there are sets). D-pad Left from a set or B hides it, and
Y (the Equipment Manager prompt under the right side) or a click on a set
shows it again. LB/RB are never ours. Combat
releases it, and so does Blizzard's New Set popup while it's open (the
list stays on screen).

**The list.** It has one row per possible set (`MAX_EQUIPMENT_SETS_PER_PLAYER`,
10), built at load. GamepadKit's `FocusNav` items never change. On each
refresh only the rows' visibility and each item's `neighbors` are rewritten,
so the D-pad never lands on a hidden row. The navigator runs in
`bindingsOnly` mode: override bindings on the D-pad and face buttons, no
gamepad capture. It is active only out of combat: entering combat hands the
gamepad back to the Character window, and the list stays for the mouse.

**Equipping.** `C_EquipmentSet.UseEquipmentSet`, with
`EquipmentManager_EquipSet`'s checks first (locked items, casting). The API
docs don't mark it protected.

**Binding.** GamepadKit's `BindPrompt` (a look-alike of Blizzard's, which
can't be started from addon code) returns the gamepad bar slot.
`PickupEquipmentSet` then `PlaceAction` puts the set there. The result is
read back with `GetActionInfo`: anything but "equipmentset" shows the
game's "couldn't bind" message.

**Text.** Every label and message is one of Blizzard's own strings
(`ns.GameString`), so it follows the game's language. Check new names in the
GlobalStrings table on wago.tools for the current build, then add them to
`GAME_STRINGS` in `test/fullload.js`: the suite fails on names that aren't
listed, and on English left in a run with every string replaced.

**Set icons in the bags and bank** (`BagIcons.lua`). `C_EquipmentSet.GetItemLocations`
says which bag slot each of a set's items is in (unpacked with Blizzard's
`EquipmentManager_GetLocationData`). A watcher on our own frame reads the
buttons of the open bag windows and the bank, and draws the set's icon as plain textures
on the matching ones. No hooks, child frames or fields go on Blizzard's
buttons. This works with the mouse UI too.

**Still to verify in game:**

- More menu: Delete shows Blizzard's dialog (not our look-alike) for the
  first sets, A and B answer it, and the list gets the gamepad back. No
  "action blocked" errors after deleting or renaming.
- Y Save, on the worn set too, shows Blizzard's dialog, for the right
  set, and saves it with its shirt and tabard slots left alone.
- More menu: our name box lines up with Blizzard's and takes the typing.
- Set icons in the bags and bank: `GetItemLocations` answers as expected for every item, moving and sorting items keeps up, and the
  gamepad's bag actions (use, equip, sell) stay free of taint errors.
- Whether thrown weapons stack on this client and can be in a set (the icon
  then sits above the quantity).

- A set that ignores the shirt still ignores it after Y Save.
- Mouse clicks on our New Set card don't work in combat (the secure button
  is taken off then); check that it comes back after combat.

## Testing

`test/run-all.sh` (or `just test`) parses every file as Lua 5.1, checks the
local-variable limit and leaked globals, then loads the addon in fengari on
top of `test/lib/wowstub.lua` and plays out the scenarios in
`test/fullload.js`. Art, sound, taint and the real client's combat
restrictions still need checking in game.

## Releasing

1. Add the version's section to `CHANGELOG.md` (`## 1.2.3`), written for
   players.
2. Set `## Version: 1.2.3` in `src/EquipmentManagerForGamepad.toc`.
3. Commit, tag and push:

   ```sh
   git tag -a v1.2.3 -m "Equipment Manager for Gamepad 1.2.3"
   git push origin main v1.2.3
   ```

Pushing the tag runs `.github/workflows/release.yml`. It checks the tag
against the TOC version and the changelog, runs the tests, and publishes a
GitHub release with `EquipmentManagerForGamepad-1.2.3.zip` (unzips into `Interface/AddOns`)
and that version's changelog section as the notes.
