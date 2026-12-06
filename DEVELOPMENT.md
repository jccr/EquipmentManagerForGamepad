# Developing Equipment Manager for Gamepad

## Repo layout

```
src/        the addon, exactly as it's installed (TOC and Lua)
  GamepadKit/    embedded library, copied unchanged from TotemBarForGamepad
                 (fix bugs there and copy them back)
  Core.lua       settings, defaults, secret-value and message helpers
  GearSets.lua   reading, equipping and binding sets (C_EquipmentSet)
  SetList.lua    the set list (rows, gamepad navigation), used by both:
  Window.lua     the Equipment Manager window
  Docked.lua     the list in the Character window's Equipment Manager tab
  Settings.lua   Options > AddOns > Equipment Manager for Gamepad, key binding names
  Events.lua     game events
  Bindings.xml   the Show Equipment Manager key binding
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
- Windows: `C:/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns`

Set `WOW_ADDONS` to use another folder. If any test fails, nothing is copied.
The first install needs a game restart. After that, `/reload` is enough.
Saved settings live in the game's `WTF` folder, not the addon folder.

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
pane, ending 88 above its bottom so Blizzard's New Set button stays
visible. The footer legend goes under the pane.
Nothing of Blizzard's is hooked or changed.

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
the Show Equipment Manager binding shows it again. LB/RB are never ours. Combat
releases it. Blizzard's New Set popup hides the panel while it's open.

**The lists.** Each has one row per possible set (`MAX_EQUIPMENT_SETS_PER_PLAYER`,
10), built at load. GamepadKit's `FocusNav` items never change. On each
refresh only the rows' visibility and each item's `neighbors` are rewritten,
so the D-pad never lands on a hidden row. The navigator runs in
`bindingsOnly` mode: override bindings on the D-pad and face buttons, no
gamepad capture. It is active only out of combat, and the combat event closes
the window.

**Equipping.** `C_EquipmentSet.UseEquipmentSet`, with
`EquipmentManager_EquipSet`'s checks first (locked items, casting). The API
docs don't mark it protected.

**Binding.** GamepadKit's `BindPrompt` (a look-alike of Blizzard's, which
can't be started from addon code) returns the gamepad bar slot.
`PickupEquipmentSet` then `PlaceAction` puts the set there. The result is
read back with `GetActionInfo`: anything but "equipmentset" shows the
game's "couldn't bind" message.

**Still to verify in game** (none of this has been seen yet):

- Panel on the tab: it covers the empty list, New Set shows under it, the
  legend sits under the window without hiding New Set, the 225-wide cards
  fit. Up from New Set: `SmartNavigation:GetCurrentButton()` should be
  `EquipmentManagerPane.NewSet` while Blizzard's cursor is on it; then D-pad Up comes back to
  the last set. (Down past the last set releases the gamepad, but
  Blizzard's cursor doesn't land on New Set: seen 2026-12-05.) Earlier (2026-12-05) a MEDIUM panel there drew
  nothing while ForeverBank's MEDIUM window did; the DIALOG one should. Blizzard's sheet gets the D-pad back after Left or B. Our footer
  legend says "B Close" where B means "back". Switching tabs with LB/RB while the list has focus.
- Save: `SaveEquipmentSet` from addon code after marking the set's ignored
  slots (`GetIgnoredSlots`, `IgnoreSlotForSave`), with the marks put back
  afterwards. Check that a set ignoring the shirt still ignores it, and
  that `CONFIRM_SAVE_EQUIPMENT_SET` reads well in the "press again" message.
- `UseEquipmentSet` from addon code equips without a taint warning.
- `GetActionInfo` on a bound set returns `"equipmentset"`. If it says
  otherwise, the bind still works but shows "Couldn't bind it there".
- The card and tick atlases (`UI-Character-Info-OutfitCard*`,
  `UI-Character-Info-Icon-Tick`) exist on this client. Plain colors are the
  fallback.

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
