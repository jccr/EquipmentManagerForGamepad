// Loads every Equipment Manager for Gamepad file in TOC order inside fengari on top of
// lib/wowstub.lua, then plays out its scenarios through the addon's own
// event handler: the list on the Character window's Equipment Manager tab
// with mouse and gamepad, saving, binding, deleting, the New Set popup and
// events.
//
//   node fullload.js <addon dir>
const fs = require('fs'), path = require('path');
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require('fengari');
const [,, addonDir] = process.argv;
if (!addonDir) { console.error('usage: node fullload.js <addon dir>'); process.exit(2); }
const toc = fs.readdirSync(addonDir).find(f => f.endsWith('.toc'));
// The TOC's Lua files (XML files are left out: the stub has no XML loader).
const files = fs.readFileSync(path.join(addonDir, toc), 'utf8').split(/\r?\n/)
  .map(l => l.trim()).filter(l => l && !l.startsWith('#') && l.endsWith('.lua')).map(l => l.replace(/\\/g, '/'));
const addonName = toc.replace(/\.toc$/, '');

function newState() {
  const L = lauxlib.luaL_newstate(); lualib.luaL_openlibs(L);
  const check = (status, what) => { if (status) throw new Error(what + ': ' + to_jsstring(lua.lua_tostring(L, -1))); };
  const run = (code, name) => { check(lauxlib.luaL_loadbuffer(L, to_luastring(code), null, to_luastring(name)), name); check(lua.lua_pcall(L, 0, 0, 0), name); };
  run(fs.readFileSync(path.join(__dirname, 'lib', 'wowstub.lua'), 'utf8'), 'stub');
  return { L, check, run };
}

// Runs `before` (Lua), then each file as WoW does: with (addonName, ns).
// The namespace is kept in the global NS for the scenarios.
function load({ L, check, run }, before) {
  run(before + '\nNS = {}', 'setup');
  for (const f of files) {
    check(lauxlib.luaL_loadbuffer(L, to_luastring(fs.readFileSync(path.join(addonDir, f), 'utf8')), null, to_luastring(f)), f);
    lua.lua_pushstring(L, to_luastring(addonName)); lua.lua_getglobal(L, to_luastring('NS'));
    check(lua.lua_pcall(L, 2, 0, 0), 'load ' + f);
  }
}

// Blizzard's strings the addon uses. Each was found in the GlobalStrings table
// of build 1.60.1.71619 (wago.tools, 2026-12-27), marked for use in the game.
// A name that isn't there would quietly stay English in every language.
const GAME_STRINGS = [
  'ACTION_LABEL_CHANGE_NAME_AND_ICON_FOR_SET', 'ACTION_LABEL_DELETE_SET',
  'ACTION_LABEL_SELECT', 'BACK', 'BANK',
  'CANCEL', 'CLOSE',
  'COMMUNITIES_CREATE', 'COMMUNITIES_CREATE_DIALOG_ICON_SELECTION_BUTTON',
  'CONFIRM_DELETE_EQUIPMENT_SET', 'CONFIRM_SAVE_EQUIPMENT_SET',
  'CONTEXT_ACTION_LABEL_BIND_TO_GAMEPAD_ACTION_BAR', 'CONTEXT_ACTION_LABEL_MORE_ACTIONS',
  'EMBLEM_SYMBOL', 'EQUIPMENT_SETS',
  'EQUIPMENT_SETS_CANT_RENAME', 'EQUIPMENT_SETS_TOO_MANY',
  'EQUIPSET_EQUIP', 'ERR_CLIENT_LOCKED_OUT',
  'ERR_INTERNAL_ERROR', 'ERR_NOT_IN_COMBAT',
  'FRAME_ACTION_CHANGE_PAGE', 'GAMEPAD_BIND_FAILURE_GENERIC_FAIL',
  'GAMEPAD_BIND_FAILURE_INVALID_STANDARD_SLOT', 'GAMEPAD_EDIT_FRAME_BIND_INFO_FRAME_BIND_INSTRUCTION',
  'HUD_EDIT_MODE_BAGS_LABEL', 'HUD_EDIT_MODE_SETTING_ACTION_BAR_ICON_SIZE',
  'HUD_EDIT_MODE_SETTING_ACTION_BAR_NUM_ICONS',
  'NO',
  'PAPERDOLL_EQUIPMENTMANAGER', 'PAPERDOLL_NEWEQUIPMENTSET',
  'PROMPT_TOGGLE_CATEGORY', 'SAVE',
  'YES',
];
for (const f of files) {
  const text = fs.readFileSync(path.join(addonDir, f), 'utf8');
  for (const [, name] of text.matchAll(/(?:GameString|SetQuestion|Text)\(\s*"([A-Z_0-9]+)"/g))
    if (!GAME_STRINGS.includes(name)) throw new Error(f + ': ' + name + ' is not in GAME_STRINGS: check that the game has it');
}

// Another language: every string reads <NAME>, so any English left shows.
const t = newState();
load(t, GAME_STRINGS.map(n => `${n} = "<${n}>${/^CONFIRM_|^EQUIPMENT_SETS$/.test(n) ? ' %s' : ''}"`).join('\n'));
t.run(`
local function check(what, text)
  local rest = tostring(text):gsub("<[A-Z_0-9]+>", ""):gsub("Tank", "")
  -- What's left may be button names standing in for their art.
  for _, key in ipairs({ "View", "LB", "RB" }) do rest = rest:gsub(key, "") end
  if type(text) ~= "string" or not text:find("<", 1, true) or rest:find("%a%a") then
    error("not in the game's language: " .. what .. ": " .. tostring(text))
  end
  io.write("ok    language: ", what, "\\n")
end
local list, more = NS.dockedList, NS.moreMenu
PAD_ACTIVE, GAMEPAD_UI, GAMEPAD_BAR, CHARACTER_TAB_OPEN = true, true, true, true
SETS = { { id = 1, name = "Tank" } }
Frame()
check("set footer", list.nav.legend.text:GetText())
Press("PAD4"); Release("PAD4")
check("save question", more.confirm.text:GetText())
check("yes", EquipmentManagerForGamepadConfirmYes.text:GetText())
check("no", EquipmentManagerForGamepadConfirmNo.text:GetText())
C_EquipmentSet.SaveEquipmentSet = function() error("nope") end
Press("PAD1")
check("failed save", MESSAGES[#MESSAGES])
Press("PADBACK")
check("menu rows", more.rows[1].text:GetText() .. more.rows[2].text:GetText())
check("menu footer", more.nav.legend.text:GetText())
Press("PADDDOWN"); Press("PAD1")
check("delete question", more.confirm.text:GetText())
Press("PAD2"); Press("PADDDOWN")
check("New Set footer", list.nav.legend.text:GetText())
check("New Set card", list.newRow.text:GetText())
Press("PAD2")
SMARTNAV_BUTTON = { GetCenter = function() return 380, 700 end }
CharacterFrame.RightPaneToggleButton = SMARTNAV_BUTTON
Frame()
local found
for _, f in ipairs(FRAMES) do if f == NS.shortcutHint then found = f end end
check("Y prompt", found and found:IsShown() and NS.shortcutText:GetText())
local popup = CreateFrame("Frame", "GearManagerPopupFrame")
popup.mode, popup.iconDataProvider = 1, {}
popup.GetNumIcons = function() return 20 end
popup.GetIconByIndex = function(_, i) return i end
popup.BorderBox = { CancelButton = CreateFrame("Button"), IconSelectorEditBox = CreateFrame("EditBox") }
popup.BorderBox.IconSelectorEditBox.GetText = function() return "Tank" end
Frame()
check("new set window footer", NS.popupNav.legend.text:GetText())
Press("PAD4")
check("name taken", MESSAGES[#MESSAGES])
for _, f in ipairs(FRAMES) do
  if f.events.EQUIPMENT_SWAP_FINISHED then f.scripts.OnEvent(f, "ADDON_LOADED", "EquipmentManagerForGamepad") end
end
for _, control in ipairs(CONTROLS) do
  check("options " .. control.kind, control.setting and control.setting.name or control.init.header)
end
`, 'language');

const s = newState();
load(s, '');
for (const f of files) console.log('loaded', f);
s.run(`
local failures = 0
local function expect(what, got, want)
  if got ~= want then failures = failures + 1; io.write("FAIL  ", what, ": got ", tostring(got), ", want ", tostring(want), "\\n")
  else io.write("ok    ", what, "\\n") end
end

-- The addon's event frame: the one that registered EQUIPMENT_SWAP_FINISHED.
local events
for _, f in ipairs(FRAMES) do if f.events.EQUIPMENT_SWAP_FINISHED then events = f end end
local function ev(name, ...) events.scripts.OnEvent(events, name, ...) end

-- What the player sees. Cards: name, * worn, > selected. Focus: the
-- focused card's name, or "new" on the New Set card.
local D = EquipmentManagerForGamepadDocked
local DL = NS.dockedList
local DF = EquipmentManagerForGamepadDockedFocus
local MAX = 10
local function Rows(list)
  local out = {}
  for i = 1, MAX do
    local row = (list or DL).rows[i]
    if row:IsShown() then
      out[#out + 1] = row.text:GetText() .. (row.check:IsShown() and "*" or "") .. (row.selectedArt:IsShown() and ">" or "")
    end
  end
  return table.concat(out, ",")
end
local function Legend(list) local l = (list or DL).nav.legend return l and l:IsShown() and l.text:GetText() or "" end
local function Focus(list)
  list = list or DL
  if list.nav.index == list.newItem then return "new" end
  local row = list.rows[list.nav.index]
  return row and row.text:GetText()
end
local function OpenTab() CHARACTER_TAB_OPEN = true; Frame() end
local function CloseTab() CHARACTER_TAB_OPEN = false; Frame() end

-- The options page waits for the addon's own saved settings.
ev("ADDON_LOADED", "SomeOtherAddon")
expect("another addon loading: no options page yet", #CONTROLS, 0)
EquipmentManagerForGamepadDB = { bankIcons = false, iconSize = 99, maxIcons = "two" }
ev("ADDON_LOADED", "EquipmentManagerForGamepad")
local kinds = {}
for i, control in ipairs(CONTROLS) do kinds[i] = control.kind end
expect("options page: no dropdowns (they taint)", table.concat(kinds, ","), "header,checkbox,checkbox,slider,slider")
local function Option(key) return SETTINGS["EQUIPMENTMANAGERFORGAMEPAD_" .. key] end
expect("options: a saved choice is kept", Option("bankIcons"):GetValue(), false)
expect("options: a missing one is the default", Option("bagIcons"):GetValue(), true)
expect("options: unusable ones too", Option("iconSize"):GetValue() .. "," .. Option("maxIcons"):GetValue(), "12,2")
Option("bankIcons"):SetValue(true)
expect("options: a change is saved", EquipmentManagerForGamepadDB.bankIcons, true)

-- No key binding or window of its own.
expect("no window", rawget(_G, "EquipmentManagerForGamepadWindow"), nil)
expect("no toggle binding target", rawget(_G, "EquipmentManagerForGamepadToggle"), nil)

-- Sets: the spec-assigned one first (Blizzard's order); the worn one ticked
-- and selected.
SETS = {
  { id = 11, name = "Tank", ignored = { [4] = true, [19] = true } },
  { id = 12, name = "Healing", spec = 2, equipped = true },
  { id = 13, name = "Fishing", lost = 2 },
}
PAD_ACTIVE, GAMEPAD_UI = true, true
OpenTab()
expect("opens with the tab", D:IsShown(), true)
expect("cards in Blizzard's order, worn ticked and selected", Rows(), "Healing*>,Tank,Fishing")
expect("worn set: no Equip, Save still offered; no Bind without the gamepad bar", Legend(), "Y Save      View More      B Back")
expect("focus starts on the worn set", Focus(), "Healing")
expect("navigation holds the D-pad", OVERRIDES.PADDDOWN ~= nil and OVERRIDES.PAD1 ~= nil, true)

-- Moving selects; the legend follows the selection.
Press("PADDDOWN")
expect("down: next card", Focus(), "Tank")
expect("moving selects", Rows(), "Healing*,Tank>,Fishing")
Press("PADDRIGHT")
expect("Right on a card stays", Focus(), "Tank")
expect("legend: the face buttons for the focused set", Legend(), "A Equip      Y Save      View More      B Back")
Press("PADDDOWN"); Press("PADDDOWN")
expect("down past the last card: New Set", Focus(), "new")
Press("PADDUP")
expect("up from New Set: the last card", Focus(), "Fishing")
Press("PADDUP")

-- A on a card equips; a locked item stops the swap with the game's message.
SETS[1].locked = true
MESSAGES = {}
Press("PAD1")
expect("locked set: not equipped", EQUIPPED, nil)
expect("locked set: message", #MESSAGES, 1)
SETS[1].locked = nil
Press("PAD1")
expect("A on a card equips it, the list stays", EQUIPPED == 11 and D:IsShown() and DF:IsShown(), true)
SETS[2].equipped, SETS[1].equipped = false, true
ev("EQUIPMENT_SWAP_FINISHED", true, 11); NextFrame()
expect("tick follows the swap, selection kept", Rows(), "Healing,Tank*>,Fishing")
expect("now worn: no Equip, Save still offered", Legend(), "Y Save      View More      B Back")

-- Save: the flyouts changed a piece, so Tank isn't fully worn any more.
SETS[1].equipped = false
IGNORE_MARKS = { [2] = true } -- whatever Blizzard's pane had marked
ev("PLAYER_EQUIPMENT_CHANGED"); NextFrame()
expect("changed gear: Save offered", Legend(), "A Equip      Y Save      View More      B Back")
local function PressY() Press("PAD4"); Release("PAD4") end
local SC = NS.moreMenu.confirm
PressY()
expect("Y asks first", SAVED == nil and SC:IsShown() and SC.text:GetText(), "Would you like to save the equipment set Tank?")
expect("the dialog has the gamepad", DF:IsShown(), false)
ev("BAG_UPDATE"); NextFrame(); Frame()
expect("a bag update doesn't close it", SC:IsShown() and not DF:IsShown(), true)
Press("PAD4"); Release("PAD4")
expect("Y again does nothing", SAVED == nil and SC:IsShown(), true)
Press("PAD2")
expect("B: not saved, back on the set", SAVED == nil and not SC:IsShown() and DF:IsShown() and Focus(), "Tank")
MESSAGES = {}
PressY(); Press("PAD1")
expect("A saves Tank", SAVED and SAVED.id, 11)
expect("and stays quiet, as Blizzard's does", #MESSAGES, 0)
expect("back on the set after saving", not SC:IsShown() and DF:IsShown() and Focus(), "Tank")
expect("saved with Tank's own ignored slots", SAVED and SAVED.ignored, "4,19")
expect("the earlier marks are put back", IGNORE_MARKS[2] == true and IGNORE_MARKS[4] == nil, true)
SAVED = nil
Press("PADDUP"); PressY(); Press("PAD1")
expect("Save on Healing", SAVED and SAVED.id, 12)
SAVED = nil
Press("PADDDOWN")
COMBAT = true; MESSAGES = {}
PressY()
expect("in combat: nothing asked or saved", not SC:IsShown() and SAVED == nil, true)
COMBAT = false
local realSave = C_EquipmentSet.SaveEquipmentSet
C_EquipmentSet.SaveEquipmentSet = function() error("nope") end
MESSAGES = {}
PressY(); Press("PAD1")
expect("a failed save says so", MESSAGES[#MESSAGES], "Tank: Internal Error")
C_EquipmentSet.SaveEquipmentSet = realSave
NS.lastError = nil
NextFrame()
PressY()
CloseTab(); OpenTab()
expect("tab reopened: no question left", not SC:IsShown() and DF:IsShown(), true)

-- Sets deleted while open: focus moves off the gone card.
SETS[1].equipped = true
CloseTab(); OpenTab()
expect("focus on the worn set", Focus(), "Tank")
Press("PADDDOWN")
expect("focus on the last set", Focus(), "Fishing")
table.remove(SETS, 3)
ev("EQUIPMENT_SETS_CHANGED"); NextFrame()
expect("deleted set gone", Rows(), "Healing,Tank*>")
expect("focus moved to the selected card", Focus(), "Tank")
CloseTab()

-- Mouse only: click selects, double-click equips, no gamepad bindings.
PAD_ACTIVE = false
SETS = { { id = 21, name = "PvP" }, { id = 22, name = "Gather", equipped = true } }
EQUIPPED = nil
OpenTab()
expect("mouse: shown", D:IsShown(), true)
expect("mouse: no gamepad bindings", OVERRIDES.PAD1, nil)
DL.rows[1]:Click()
expect("mouse: click selects, doesn't equip", Rows() == "PvP>,Gather*" and EQUIPPED == nil, true)
DL.rows[1].scripts.OnEnter(DL.rows[1])
expect("mouse: hover shows the hover card, name stays", DL.rows[1].hoverArt:IsShown() and DL.rows[1].text:IsShown(), true)
DL.rows[1].scripts.OnLeave(DL.rows[1])
expect("mouse: leaving hides it", DL.rows[1].hoverArt:IsShown(), false)
DL.rows[1]:DoubleClick()
expect("mouse: double-click equips", EQUIPPED, 21)
CloseTab()

-- The panel in detail, with the gamepad.
expect("side panel: narrow enough for the tab", DL.width <= 225, true)
PAD_ACTIVE, GAMEPAD_UI, GAMEPAD_BAR = true, true, false
SETS = { { id = 31, name = "Raid" }, { id = 32, name = "Farm", equipped = true } }
EQUIPPED = nil
CHARACTER_TAB_OPEN = true
Frame()
expect("side panel: shown with the tab", D:IsShown(), true)
expect("side panel: a dialog over the whole tab, New Set included", D:GetFrameStrata() == "DIALOG"
  and D.point[2] == PaperDollFrame.EquipmentManagerPane and D.point[3] == "BOTTOMRIGHT" and D.point[5] == 4, true)
expect("side panel: the legend in place of the window's own footer", NS.dockedList.nav.legend.point[1] == "TOPLEFT"
  and NS.dockedList.nav.legend.point[2] == CharacterFrame and NS.dockedList.nav.legend.point[3] == "BOTTOMLEFT", true)
expect("side panel: lists the sets", Rows(DL), "Raid,Farm*>")
expect("side panel: the scroll frame is told its rows changed", (DL.scroll.childRectUpdates or 0) > 0, true)
expect("side panel: takes the gamepad when the tab opens", DF:IsShown(), true)
local function GlowShown()
  local g = _G.EquipmentManagerForGamepadDockedGlow
  for _, r in ipairs(g.regions or {}) do if r.atlas == "gamepad-menuproxy-focus-prototype" then return g:IsShown() end end
end
expect("side panel: the menu glow shows while it has the gamepad", GlowShown(), true)
expect("side panel: focus on the worn set", Focus(DL), "Farm")
expect("side panel: D-pad is ours", OVERRIDES.PADDUP ~= nil, true)
expect("side panel: LB/RB stay with the Character window", OVERRIDES.PADLSHOULDER == nil and OVERRIDES.PADRSHOULDER == nil, true)
Press("PADDUP"); Press("PAD1")
expect("side panel: A equips", EQUIPPED, 31)
expect("side panel: stays open after equipping", D:IsShown() and DF:IsShown(), true)
Press("PADDDOWN")
expect("side panel: down to Farm", Focus(DL), "Farm")
expect("side panel: B says Back", Legend(DL):find("Back", 1, true) ~= nil, true)
Press("PADDDOWN")
expect("side panel: Down past the last set: our New Set card", DL.nav.index == DL.newItem and DL.newRow:IsShown(), true)
expect("side panel: our New Set right after the last set", DL.newRow.point[5], -DL.count * NS.ROW_PITCH)
expect("side panel: its footer", Legend(DL), "A New Set      B Back")
expect("side panel: the New Set card lit, the set's light off", DL.newRow.selectedArt:IsShown()
  and not DL.rows[DL.selected].selectedArt:IsShown(), true)
expect("side panel: A on it goes to the secure New Set button", OVERRIDES.PAD1.button, "EquipmentManagerForGamepadNewSet")
local newSetClicked
PaperDollFrame.EquipmentManagerPane.NewSet:SetScript("OnClick", function() newSetClicked = true end)
Press("PAD1")
expect("side panel: which clicks Blizzard's New Set", newSetClicked, true)
-- The mouse: the secure button is laid over our card (screen coordinates,
-- cut to the list), so a click on the card runs Blizzard's New Set.
DL.newRow.rect = { left = 20, right = 214, top = 300, bottom = 256 }
DL.scroll.rect = { left = 10, right = 230, top = 500, bottom = 280 }
D.scripts.OnUpdate(D, 0.016)
local nb = EquipmentManagerForGamepadNewSet
expect("side panel: secure New Set laid over our card, cut to the list", nb.point and nb.point[1] == "BOTTOMRIGHT"
  and nb.point[4] == 214 and nb.point[5] == 280, true)
nb.scripts.OnEnter(nb)
expect("side panel: hovering it lights our card", DL.newRow.hoverArt:IsShown(), true)
nb.scripts.OnLeave(nb)
DL.newRow.rect, DL.scroll.rect = nil, nil
Press("PADDUP")
expect("side panel: Up from New Set goes to the last set", Focus(DL), "Farm")
expect("side panel: back on the set, it's lit again", DL.rows[DL.selected].selectedArt:IsShown()
  and not DL.newRow.selectedArt:IsShown(), true)
Press("PADDDOWN")
Press("PADDDOWN")
expect("side panel: Down past New Set hands the gamepad back", DF:IsShown() == false and OVERRIDES.PADDDOWN == nil, true)
Frame()
expect("side panel: Up isn't ours while Blizzard's cursor is elsewhere", OVERRIDES.PADDUP, nil)
SMARTNAV_BUTTON = PaperDollFrame.EquipmentManagerPane.NewSet
Frame()
expect("side panel: Blizzard's cursor onto its covered New Set: ours takes over", DF:IsShown() and DL.nav.index == DL.newItem, true)
local patch = NS.dockedChevronPatch
D.scripts.OnUpdate(D, 0.016)
expect("side panel: a patch over Blizzard's chevron", patch ~= nil and patch:IsShown() or NS.lastError, true)
-- A card's icon under it: redrawn in the patch (a copy, same art).
local icon = DL.rows[1].icon
icon.rect = { left = 110, right = 140, top = 225, bottom = 205 }
icon.texture = 4242
D.scripts.OnUpdate(D, 0.016)
local copied
for _, child in ipairs(patch.children or {}) do
  for _, r in ipairs(child.regions or {}) do if r.texture == 4242 and r.shown then copied = true end end
end
expect("side panel: a card's icon under the patch is redrawn in it", copied, true)
icon.rect = nil
expect("side panel: patch covers it (and its bob), on whole pixels", patch.point[4] >= 125 and patch.point[4] < 126
  and patch.point[5] <= 200 and patch.point[5] > 199 and math.abs(patch.point[4] / (768 / 1080) % 1) < 1e-6, true)
expect("side panel: our chevron above the patch", DL.nav.chevron:GetFrameLevel() > patch:GetFrameLevel(), true)
-- Kept inside the panel's background (not over its edge and glow).
NS.dockedBackground.rect = { left = 110, right = 300, top = 600, bottom = 100 }
D.scripts.OnUpdate(D, 0.016)
expect("side panel: patch stops at the background's edge", patch.point[4] >= 125 and patch.point[4] < 126 and patch:IsShown(), true)
NS.dockedBackground.rect = nil
SMARTNAV_BUTTON = nil
D.scripts.OnUpdate(D, 0.016)
expect("side panel: cursor elsewhere, no patch", patch:IsShown(), false)
SMARTNAV_BUTTON = PaperDollFrame.EquipmentManagerPane.NewSet
-- While it's there, Down from New Set and Up from the first set wrap.
Press("PADDDOWN")
expect("side panel: cursor hidden: Down from New Set wraps to the first set", DF:IsShown() and DL.nav.index, 1)
Press("PADDUP")
expect("side panel: cursor hidden: Up from the first set wraps to New Set", DF:IsShown() and DL.nav.index == DL.newItem, true)
-- Left (or B) leaves, and the list doesn't grab it straight back.
Press("PADDLEFT")
Frame()
expect("side panel: Left leaves with the cursor there: no bounce", DF:IsShown(), false)
expect("side panel: no Up shortcut", OVERRIDES.PADDUP, nil)
-- Blizzard's cursor moves off, then back onto the covered New Set: ours again.
SMARTNAV_BUTTON = nil
Frame()
SMARTNAV_BUTTON = PaperDollFrame.EquipmentManagerPane.NewSet
Frame()
expect("side panel: cursor back on the covered New Set: ours again", DF:IsShown() and DL.nav.index == DL.newItem, true)
Press("PADDUP")
expect("side panel: Up from New Set goes to the last set", Focus(DL), "Farm")
-- Cursor elsewhere: Up from the first set hands the gamepad back.
SMARTNAV_BUTTON = nil
for _ = 1, 5 do if DL.nav.index ~= 1 then Press("PADDUP") end end
Press("PADDUP")
Frame()
expect("side panel: Up from the first set leaves (cursor visible elsewhere)", DF:IsShown() == false and OVERRIDES.PADDUP == nil, true)
DL.rows[1]:Click()
Press("PADDLEFT")
expect("side panel: Left from a card hands the gamepad back", DF:IsShown(), false)
expect("side panel: our D-pad bindings gone", OVERRIDES.PADDUP == nil and OVERRIDES.PAD1 == nil, true)
expect("side panel: still shown", D:IsShown(), true)
DL.rows[2]:Click()
Press("PAD2")
expect("side panel: B hands the gamepad back", DF:IsShown(), false)
expect("side panel: the glow goes with it", GlowShown(), false)
DL.rows[1]:Click()
expect("side panel: clicking a set takes the gamepad, on that set", DF:IsShown() and Focus(DL), "Raid")
DL.rows[2]:Click()
expect("side panel: clicking another moves the chevron", Focus(DL), "Farm")
Press("PADDRIGHT")
expect("side panel: Right stays on the set", DF:IsShown() and Focus(DL), "Farm")
DL.rows[1]:Click()
Press("PADDUP")
expect("side panel: Up from the first set hands the gamepad back", DF:IsShown(), false)
DL.rows[2]:Click()
Press("PAD2")
DL.rows[2]:Click()
Frame()
expect("side panel: the watcher doesn't steal focus again", DF:IsShown(), true)
SMARTNAV_BUTTON = PaperDollFrame.EquipmentManagerPane.NewSet
Frame()
expect("side panel: focused, Up stays the list's", OVERRIDES.PADDUP.owner ~= EquipmentManagerForGamepadDockedBackIn, true)
SMARTNAV_BUTTON = nil

-- Bind from the side panel: the prompt takes over, then focus comes back.
GAMEPAD_BAR = true
ev("EQUIPMENT_SETS_CHANGED"); NextFrame()
expect("side panel: X Bind with the gamepad bar", Legend(DL):find("Bind", 1, true) ~= nil, true)
expect("side panel: X goes to the close-then-bind button", OVERRIDES.PAD3 and OVERRIDES.PAD3.button, "EquipmentManagerForGamepadCloseAndBind")
Press("PAD3")
expect("side panel: X closes the Character window", CharacterFrame:IsShown(), false)
expect("side panel: prompt up, list released", EquipmentManagerForGamepadBindPrompt:IsShown() and not DF:IsShown(), true)
Frame()
expect("side panel: the panel goes with the window", D:IsShown(), false)
Press("PAD3")
expect("side panel: set placed", ACTIONS[107] and ACTIONS[107][2], "Farm")
CharacterFrame:Show(); CHARACTER_TAB_OPEN = true
Frame()
expect("side panel: back with the window, on the same set", DF:IsShown() and Focus(DL), "Farm")
-- The game reports no keys for the gamepad action buttons: Blizzard's layout.
local savedActionBindings = {}
for i = 1, 8 do savedActionBindings[i] = BINDINGS["GAMEPADACTIONBUTTON" .. i]; BINDINGS["GAMEPADACTIONBUTTON" .. i] = nil end
Press("PAD3")
local promptOwned = 0
for _, key in ipairs({ "PADDLEFT", "PADDUP", "PADDRIGHT", "PADDDOWN", "PAD1", "PAD2", "PAD3", "PAD4" }) do
  if OVERRIDES[key] and OVERRIDES[key].owner == EquipmentManagerForGamepadBindPrompt then promptOwned = promptOwned + 1 end
end
expect("bind prompt: no reported keys, still takes all 8 buttons", promptOwned, 8)
Press("PAD2")
expect("bind prompt: B on its own backs out", EquipmentManagerForGamepadBindPrompt:IsShown(), false)
for i = 1, 8 do BINDINGS["GAMEPADACTIONBUTTON" .. i] = savedActionBindings[i] end
CharacterFrame:Show(); CHARACTER_TAB_OPEN = true
NextFrame(); Frame()

-- Combat releases the gamepad; the panel stays for the mouse.
local dockedNavEvents
for _, f in ipairs(FRAMES) do
  if f.events.PLAYER_REGEN_DISABLED and f.events.GAME_PAD_CONNECTED then dockedNavEvents = f break end
end
dockedNavEvents.scripts.OnEvent(dockedNavEvents, "PLAYER_REGEN_DISABLED")
COMBAT = true
expect("side panel combat: gamepad released", DF:IsShown() == false and OVERRIDES.PAD1 == nil, true)
DL.rows[1]:Click()
expect("side panel combat: a click can't take it back", DF:IsShown(), false)
expect("side panel combat: still shown", D:IsShown(), true)
COMBAT = false

-- View opens the More menu on the focused set; B or View closes it.
local MM = NS.moreMenu
DL.rows[1]:Click()
expect("more: list has the gamepad", DF:IsShown(), true)
expect("more: View is the list's", OVERRIDES.PADBACK ~= nil and OVERRIDES.PADBACK.owner == DF, true)
local target = Focus(DL)
local targetID = DL:SelectedSet().id
local before = #SETS
Press("PADBACK"); Release("PADBACK")
expect("more: the menu opens and stays after the release", MM.frame:IsShown(), true)
expect("more: the list lets go of the gamepad", DF:IsShown(), false)
expect("more: its rows", MM.rows[1].text:GetText() .. "," .. MM.rows[2].text:GetText(), "Change Name/Icon,Delete Set")
expect("more: footer", MM.nav.legend.text:GetText(), "A Select      B Close")
expect("more: first row lit", MM.rows[1].highlight:IsShown() and not MM.rows[2].highlight:IsShown(), true)
expect("more: A goes to the secure row", OVERRIDES.PAD1.button, "EquipmentManagerForGamepadMoreRename")
Frame()
expect("more: no Y shortcut or list meanwhile", DF:IsShown() or NS.shortcutHint:IsShown(), false)
Press("PAD2")
expect("more: B closes it, back to the same set", not MM.frame:IsShown() and DF:IsShown() and Focus(DL), target)
Press("PADBACK"); Press("PADBACK")
expect("more: View closes it too", MM.frame:IsShown() == false and DF:IsShown(), true)

-- Delete with a button in Blizzard's list: Blizzard's own dialog.
local function OpenDelete() Press("PADBACK"); Press("PADDDOWN") end
local clickedFor
local row = CreateFrame("Button")
row.setID = targetID
row.DeleteButton = CreateFrame("Button")
row.DeleteButton:SetScript("OnClick", function() clickedFor = row.setID NATIVE_DIALOG = true end)
function PaperDollFrame.EquipmentManagerPane.ScrollBox:GetFrames() return { row } end
function StaticPopup_Visible(which) if NATIVE_DIALOG and which == "CONFIRM_DELETE_EQUIPMENT_SET" then return "StaticPopup1", {} end end
OpenDelete()
expect("delete: second row lit", MM.rows[2].highlight:IsShown(), true)
Press("PAD1")
expect("delete: clicks Blizzard's button for this set", clickedFor, targetID)
expect("delete: only Blizzard's dialog is up", MM.frame:IsShown() or MM.confirm:IsShown(), false)
Frame()
expect("delete: Blizzard's dialog has the gamepad", DF:IsShown() or OVERRIDES.PAD1 ~= nil, false)
expect("delete: nothing deleted by us", #SETS, before)
NATIVE_DIALOG = false
Frame()
expect("delete: No in Blizzard's dialog, back to the set", DF:IsShown() and Focus(DL), target)

-- Save with Blizzard's own buttons: press selects the set in its list,
-- release clicks its Save, which asks with its own dialog.
local pane = PaperDollFrame.EquipmentManagerPane
local asked
row:SetScript("OnClick", function() pane.selectedSetID = row.setID end)
pane.SaveSet = CreateFrame("Button")
pane.SaveSet:SetScript("OnClick", function() asked = pane.selectedSetID SAVE_DIALOG = true end)
local visible = StaticPopup_Visible
function StaticPopup_Visible(which)
  if SAVE_DIALOG and which == "CONFIRM_SAVE_EQUIPMENT_SET" then return "StaticPopup1", {} end
  return visible(which)
end
SAVED = nil
Press("PAD4")
expect("save: the press selects the set in Blizzard's list", pane.selectedSetID == targetID and asked == nil, true)
Release("PAD4")
expect("save: the release clicks Blizzard's Save for it", asked, targetID)
Frame()
expect("save: only Blizzard's dialog is up, with the gamepad", MM.confirm:IsShown() or DF:IsShown() or OVERRIDES.PAD1 ~= nil, false)
expect("save: not saved by us", SAVED, nil)
SAVE_DIALOG = false
Frame()
expect("save: answered, back to the set", DF:IsShown() and Focus(DL), target)
-- Blizzard's Save is off (the worn set): turned on for the click only.
asked = nil
pane.SaveSet:Disable()
Press("PAD4"); Release("PAD4")
expect("save: worn set, Blizzard's dialog asks too", asked == targetID and not MM.confirm:IsShown(), true)
expect("save: Blizzard's Save is off again", pane.SaveSet:IsEnabled(), false)
pane.SaveSet:Enable()
SAVE_DIALOG, asked = false, nil
Frame()
-- Blizzard's list has another set selected and no button for this one.
row.setID, pane.selectedSetID = 9999, 9999
Press("PAD4"); Release("PAD4")
expect("save: never asks about another set", asked == nil and MM.confirm:IsShown(), true)
Press("PAD2")
row.setID = targetID
-- Moving with Y held.
Press("PAD4"); Press("PADDDOWN"); Release("PAD4")
expect("save: moved with Y held, no question", asked == nil and not MM.confirm:IsShown() and DF:IsShown(), true)
Press("PADDUP")

-- No button for the set (further down than Blizzard's list builds): ours.
row.setID = 9999
clickedFor = nil
OpenDelete(); Press("PAD1")
expect("delete: our dialog asks", MM.confirm:IsShown() and clickedFor == nil and MM.confirm.text:GetText():find(target, 1, true) ~= nil, true)
Frame()
expect("delete: it has A and B, the list doesn't", OVERRIDES.PAD1.button .. "," .. OVERRIDES.PAD2.button .. "," .. tostring(DF:IsShown()),
  "EquipmentManagerForGamepadConfirmYes,EquipmentManagerForGamepadConfirmNo,false")
Press("PAD2")
expect("delete: B keeps the set", #SETS == before and not MM.confirm:IsShown() and DF:IsShown() and Focus(DL), target)
OpenDelete(); Press("PAD1"); Press("PAD1")
expect("delete: A deletes it", #SETS == before - 1 and DELETED, targetID)
ev("EQUIPMENT_SETS_CHANGED"); NextFrame()
expect("delete: the card is gone, the list has the gamepad", Rows(DL):find(target, 1, true) == nil and DF:IsShown(), true)
SETS = { { id = 31, name = "Raid", icon = "spell_40" }, { id = 32, name = "Farm", equipped = true } }
ev("EQUIPMENT_SETS_CHANGED"); NextFrame()

-- Combat closes the menu and doesn't hand the gamepad back.
Press("PADBACK")
for _, f in ipairs(FRAMES) do
  if f.events.PLAYER_REGEN_DISABLED and f.scripts.OnEvent then f.scripts.OnEvent(f, "PLAYER_REGEN_DISABLED") end
end
expect("more: combat closes it, the list stays out", MM.frame:IsShown() or DF:IsShown(), false)
Frame()
expect("more: and later too", DF:IsShown(), false)
-- Leaving the tab closes it.
DL.rows[1]:Click()
Press("PADBACK")
CloseTab()
expect("more: closes with the tab", MM.frame:IsShown() or D:IsShown(), false)
OpenTab()
DL.rows[1]:Click()

-- Blizzard's New Set popup: the list stays, but lets go of the gamepad.
expect("popup: list has the gamepad before", DF:IsShown(), true)
GearManagerPopupFrame = CreateFrame("Frame", "GearManagerPopupFrame")
-- A 4-wide grid of 8 icons on screen (2 rows), Blizzard's selection on #2.
local popupIcons = {}
GearManagerPopupFrame.IconSelector = { ScrollBox = CreateFrame("Frame") }
for i = 1, 8 do
  local icon = CreateFrame("Button")
  local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
  function icon:GetCenter() return 100 + col * 40, 500 - row * 40 end
  function icon:GetHeight() return 36 end
  function icon:GetSelectionIndex() return i end
  icon:SetScript("OnClick", function() PICKED = i end)
  popupIcons[i] = icon
end
function GearManagerPopupFrame.IconSelector:EnumerateButtons() local i = 0 return function() i = i + 1 return popupIcons[i] end end
function GearManagerPopupFrame.IconSelector:GetSelectedIndex() return 2 end
-- Blizzard's popup serves its icon list (153 icons; "spell_N" names), under its filter.
GearManagerPopupFrame.iconDataProvider = {}
POPUP_FILTER = 1
function GearManagerPopupFrame:GetNumIcons() return POPUP_FILTER == 1 and 153 or 40 end
function GearManagerPopupFrame:GetIconByIndex(i) return (POPUP_FILTER == 1 and "spell_" or "item_") .. i end
function GearManagerPopupFrame:GetSelectedIndex() return 1 end
function GearManagerPopupFrame:GetIconFilter() return POPUP_FILTER end
GearManagerPopupFrame.BorderBox = { OkayButton = CreateFrame("Button"), CancelButton = CreateFrame("Button") }
GearManagerPopupFrame.BorderBox.OkayButton:SetScript("OnClick", function() POPUP_OKAY = true GearManagerPopupFrame:Hide() end)
GearManagerPopupFrame.BorderBox.CancelButton:SetScript("OnClick", function() POPUP_CANCEL = true end)
function POPUP_CURSOR()
  local point = NS.popupNav.chevron.point
  for i, icon in ipairs(popupIcons) do if point and point[2] == icon then return i end end
end
function ns_popupLegendShown() return NS.popupNav.legend:IsShown() end
GearManagerPopupFrame:Show()
Frame()
expect("popup: the list stays on screen", D:IsShown(), true)
expect("popup: the list lets go of the gamepad", DF:IsShown() or (OVERRIDES.PAD1 ~= nil and OVERRIDES.PAD1.owner == DF), false)
DL.rows[1]:Click()
expect("popup: a click can't take it back while it's open", DF:IsShown(), false)

-- Its gamepad controls: our own icon grid over Blizzard's (all icons,
-- scrolling), A picks, Y presses Blizzard's Okay, B its Cancel.
local P = NS.popupNav
local function State() local top, cursor, picked, count = P.State() return top, cursor, picked, count end
expect("popup: our footer under it", P.legend:IsShown(), true)
expect("popup: footer", P.legend.text:GetText(), "LBRB Change Page      A Select      Y Create      B Cancel")
expect("popup: our grid over Blizzard's", P.grid:IsShown(), true)
local _, cursor0, picked0, count0 = State()
expect("popup: Blizzard's own icons", count0, 153)
expect("popup: starts on Blizzard's selected icon", cursor0, 1)
expect("popup: nothing picked yet", picked0, nil)
-- Blizzard's filter dropdown: our grid follows it.
POPUP_FILTER = 3
Frame()
expect("popup: the filter changes our list too", select(4, State()) == 40 and select(2, State()) == 1, true)
POPUP_FILTER = 1
Frame()
expect("popup: Y and B go to the secure clickers", OVERRIDES.PAD4.button .. "," .. OVERRIDES.PAD2.button,
  "EquipmentManagerForGamepadPopupCreate,EquipmentManagerForGamepadPopupCancel")
Press("PADDRIGHT"); Press("PADDDOWN")
expect("popup: Right then Down", select(2, State()), 12)
for _ = 1, 8 do Press("PADDDOWN") end
local topNow, cursorNow = State()
expect("popup: Down past the screen scrolls", cursorNow == 92 and topNow > 1, true)
Press("PADRSHOULDER")
expect("popup: RB pages down", select(2, State()), 153)
Press("PADLSHOULDER")
expect("popup: LB pages up", select(2, State()), 83)
-- The right stick scrolls: down by rows, faster when pushed further.
local topBefore = State()
local function Stick(y) P.grid.scripts.OnGamePadStick(P.grid, "Camera", 0, y) end
expect("popup: the grid takes the right stick", P.grid.scripts.OnShow ~= nil and P.grid.scripts.OnGamePadStick ~= nil, true)
Stick(-1)
Frame(0.5)
local topAfter, cursorAfter = State()
expect("popup: right stick down scrolls down", topAfter > topBefore and cursorAfter > 83, true)
Stick(1)
Frame(0.5)
expect("popup: right stick up scrolls back up", State() < topAfter, true)
Stick(0.1)
local topStill = State()
Frame(0.5)
expect("popup: a light touch does nothing", State(), topStill)
Stick(0)
for _ = 1, 20 do Press("PADLSHOULDER") end
for _ = 1, 8 do Press("PADDDOWN") end
Press("PAD1")
expect("popup: A picks the icon under the chevron", select(3, State()), "spell_83")
-- Y with no name: the popup closes through Blizzard's Cancel and we create
-- the set, named after the class, with the picked icon.
local NAME = ""
GearManagerPopupFrame.BorderBox.IconSelectorEditBox = CreateFrame("EditBox")
GearManagerPopupFrame.BorderBox.IconSelectorEditBox.GetText = function() return NAME end
GearManagerPopupFrame.BorderBox.CancelButton:SetScript("OnClick", function() POPUP_CANCEL = true GearManagerPopupFrame:Hide() end)
GearManagerPopupFrame.mode = 1
Frame()
expect("popup: the suggested name greyed in the empty box", P.placeholder:IsShown() and P.placeholder:GetText(), "Shaman")
local setsBefore = #SETS
Press("PAD4")
expect("popup: Y closes it through Blizzard's Cancel", POPUP_CANCEL == true and not GearManagerPopupFrame:IsShown(), true)
expect("popup: Y created the set, named and with our icon", #SETS == setsBefore + 1
  and SETS[#SETS].name .. "|" .. SETS[#SETS].icon, "Shaman|spell_83")
Frame()
GearManagerPopupFrame:Show()
Frame()
expect("popup: next suggestion skips the taken name", P.placeholder:GetText(), "Shaman 2")
-- A typed name that's taken: nothing happens, the popup stays.
NAME = "Shaman"
POPUP_CANCEL = false
Frame()
expect("popup: typing hides the suggestion", P.placeholder:IsShown(), false)
Press("PAD4")
expect("popup: a taken name keeps it open", GearManagerPopupFrame:IsShown() and #SETS == setsBefore + 1 and not POPUP_CANCEL, true)
-- Editing: renames the set, keeping its icon unless one is picked.
GearManagerPopupFrame.mode = 2
GearManagerPopupFrame.origName = "Shaman"
NAME = "  Tank  "
Press("PAD4")
expect("popup: Y in Edit renames the set", SETS[#SETS].name .. "|" .. tostring(GearManagerPopupFrame:IsShown()), "Tank|false")
GearManagerPopupFrame.mode = 1
NAME = ""
Frame()
expect("popup closed: our grid, footer and bindings go", P.grid:IsShown() or P.legend:IsShown()
  or (OVERRIDES.PAD4 ~= nil and OVERRIDES.PAD4.button == "EquipmentManagerForGamepadPopupCreate"), false)
POPUP_FILTER = 1
table.remove(SETS)
POPUP_CANCEL = false
GearManagerPopupFrame:Show()
Frame()
expect("popup again: nothing picked", select(3, State()), nil)
Press("PAD2")
expect("popup: B clicks Blizzard's Cancel", POPUP_CANCEL, true)
-- Blizzard's cursor sits on its covered New Set while the popup is open;
-- when it closes, our list takes the gamepad on our New Set card.
SMARTNAV_BUTTON = PaperDollFrame.EquipmentManagerPane.NewSet
Frame()
GearManagerPopupFrame:Hide()
Frame()
expect("popup closed: panel still there", D:IsShown(), true)
expect("popup closed, cursor on the covered New Set: ours takes over", DF:IsShown() and DL.nav.index == DL.newItem, true)
SMARTNAV_BUTTON = nil

-- Change name and icon: through Blizzard's New Set window, which we treat
-- as editing. Enter in its own name box would make a new set, so ours covers it.
DL.rows[1]:Click()
expect("rename: on the set", DF:IsShown() and Focus(DL), "Raid")
function GearManagerPopupFrame:GetIndexOfIcon(icon) return tonumber(tostring(icon):match("^spell_(%d+)$")) end
PaperDollFrame.EquipmentManagerPane.NewSet:SetScript("OnClick", function()
  GearManagerPopupFrame.mode = 1
  GearManagerPopupFrame.origName = ""
  GearManagerPopupFrame:Show()
end)
NAME = "typed in Blizzard's box"
Press("PADBACK"); Press("PAD1")
expect("rename: Blizzard's window opens, the menu closes", GearManagerPopupFrame:IsShown() and not MM.frame:IsShown(), true)
Frame()
expect("rename: our name box holds the set's name", P.nameBox:IsShown() and P.nameBox:GetText(), "Raid")
expect("rename: on the set's icon", select(2, State()) .. "," .. tostring(select(3, State())), "40,spell_40")
expect("rename: Y saves", P.legend.text:GetText(), "LBRB Change Page      A Select      Y Save      B Cancel")
local count = #SETS
P.nameBox:SetText("Farm")
Press("PAD4")
expect("rename: a taken name is refused", SETS[1].name .. "," .. tostring(GearManagerPopupFrame:IsShown()), "Raid,true")
P.nameBox:SetText("Raid Night")
Press("PADDLEFT"); Press("PAD1"); Press("PAD4")
expect("rename: the set changed, none added", #SETS == count and SETS[1].id .. SETS[1].name .. SETS[1].icon, "31Raid Nightspell_39")
Frame(); ev("EQUIPMENT_SETS_CHANGED"); NextFrame()
expect("rename: back on the set", DF:IsShown() and Focus(DL), "Raid Night")
expect("rename: our name box goes", P.nameBox:IsShown(), false)
-- The next New Set is a new one again.
NAME = ""
GearManagerPopupFrame:Show(); Frame()
expect("rename: over, New Set creates again", P.legend.text:GetText():find("Create", 1, true) ~= nil and not P.nameBox:IsShown(), true)
GearManagerPopupFrame:Hide(); Frame()

-- Switching tabs or closing the Character window hides it.
CHARACTER_TAB_OPEN = false
Frame()
expect("other tab: hidden", D:IsShown(), false)
expect("other tab: bindings gone", OVERRIDES.PAD1, nil)

-- Y: Equipment Manager from another tab, while Blizzard's cursor is on the right side.
local S = EquipmentManagerForGamepadShortcut
expect("shortcut: not while the left side has the cursor", S:IsShown(), false)
CharacterFrame.currentFrameFocus = 2
Frame()
expect("shortcut: shown under the right side", S:IsShown(), true)
expect("shortcut: says Equipment Manager", S.regions ~= nil and NS.shortcutHint == S, true)
expect("shortcut: Y clicks Blizzard's tab", OVERRIDES.PAD4 and OVERRIDES.PAD4.button, "PaperDollSidebarTab2")
Press("PAD4")
Frame()
expect("shortcut: the tab opens and the list takes the gamepad", D:IsShown() and DF:IsShown(), true)
expect("shortcut: hidden while the list has it", S:IsShown(), false)
expect("shortcut: Y is the list's Save again", OVERRIDES.PAD4.owner ~= S, true)
Press("PAD2")
Frame()
expect("shortcut: after Back, Y comes back into the list", OVERRIDES.PAD4 and OVERRIDES.PAD4.button, "EquipmentManagerForGamepadShortcut")
Press("PAD4")
expect("shortcut: into the list", DF:IsShown(), true)
expect("shortcut: gone at once", S:IsShown(), false)
CHARACTER_TAB_OPEN = false
CharacterFrame.currentFrameFocus = 1
Frame()
expect("shortcut: left side, not ours", S:IsShown() or OVERRIDES.PAD4 ~= nil, false)
-- Blizzard's focus still "left", but its cursor on the stats.
local stat = CreateFrame("Button")
function stat:GetCenter() return 500, 300 end
function CharacterFrameRightPaneHost:GetLeft() return 400 end
function CharacterFrameRightPaneHost:GetRight() return 633 end
SMARTNAV_BUTTON = stat
Frame()
expect("shortcut: cursor on the stats counts as the right side", OVERRIDES.PAD4 and OVERRIDES.PAD4.button, "PaperDollSidebarTab2")
function stat:GetCenter() return 100, 300 end
Frame()
expect("shortcut: cursor back on the left", OVERRIDES.PAD4, nil)
-- Where the cursor often starts: the arrow that shows or hides the right side.
CharacterFrame.RightPaneToggleButton = CreateFrame("Button")
function CharacterFrame.RightPaneToggleButton:GetCenter() return 380, 700 end
SMARTNAV_BUTTON = CharacterFrame.RightPaneToggleButton
Frame()
expect("shortcut: cursor on the right side's show/hide arrow", OVERRIDES.PAD4 and OVERRIDES.PAD4.button, "PaperDollSidebarTab2")
SMARTNAV_BUTTON = nil
CharacterFrame.currentFrameFocus = nil

-- Only with the gamepad UI.
CHARACTER_TAB_OPEN, GAMEPAD_UI = true, false
Frame()
expect("mouse UI: not shown", D:IsShown(), false)
GAMEPAD_UI = true
Frame()
expect("gamepad UI: shown", D:IsShown(), true)

-- No sets: the hint to use New Set, and the gamepad stays with the sheet.
SETS = {}
Frame()
expect("no sets: shown", D:IsShown(), true)
ev("EQUIPMENT_SETS_CHANGED"); NextFrame()
expect("no sets: the list keeps the gamepad, on New Set", DF:IsShown() and DL.nav.index == DL.newItem, true)
expect("no sets: New Set takes the first card's place", DL.newRow:IsShown() and DL.newRow.point[5], 0)
CHARACTER_TAB_OPEN = false
Frame()
CHARACTER_TAB_OPEN = true
Frame()
expect("no sets: takes the gamepad on open, on New Set", DF:IsShown() and DL.nav.index == DL.newItem, true)
CHARACTER_TAB_OPEN = false
Frame()

-- Set icons in the bags.
local bags = ContainerFrameCombinedBags
local tankOnly, shared, plain, thrown = BagButton(0, 3), BagButton(4, 12), BagButton(0, 4), BagButton(1, 1)
bags.Items = { tankOnly, shared, plain, thrown }
thrown.Count.shown = true
local function BagIcon(button, which)
  local mark = NS.bagMarks[button] and NS.bagMarks[button][which or 1]
  return mark and mark.icon:IsShown() and mark.icon:GetTexture() or nil
end
SETS = {
  { id = 11, name = "Tank", icon = 501, locations = { [1] = BagLocation(0, 3), [2] = BagLocation(4, 12), [3] = 1, [4] = -1, [5] = 0x100005 } },
  { id = 12, name = "Healing", icon = 502, locations = { [2] = BagLocation(4, 12), [18] = BagLocation(1, 1) } },
  { id = 13, name = "Fishing", icon = 503, locations = { [2] = BagLocation(4, 12) } },
}
ev("EQUIPMENT_SETS_CHANGED"); NextFrame(); Frame()
expect("bags closed: nothing drawn", next(NS.bagMarks), nil)
bags:Show(); Frame(0.01)
expect("bags: marked the moment they open", BagIcon(tankOnly), 501)
expect("bags: an item in three sets shows the first two", BagIcon(shared) .. "," .. BagIcon(shared, 2) .. "," .. #NS.bagMarks[shared], "501,502,2")
expect("bags: side by side", NS.bagMarks[shared][1].icon.point[4] .. "," .. NS.bagMarks[shared][2].icon.point[4], "-3,-17")
expect("bags: one set, one icon", BagIcon(tankOnly, 2), nil)
expect("bags: other items have none", BagIcon(plain), nil)
expect("bags: bottom right corner", NS.bagMarks[tankOnly][1].icon.point[5], 3)
expect("bags: above a quantity", BagIcon(thrown) == 502 and NS.bagMarks[thrown][1].icon.point[5], 16)
expect("bags: no child frames on Blizzard's buttons", tankOnly.children, nil)
-- The options act on open bags at once.
Option("maxIcons"):SetValue(1); Frame(0.01)
expect("options: one icon", BagIcon(shared) == 501 and BagIcon(shared, 2), nil)
Option("maxIcons"):SetValue(3); Frame(0.01)
local third = NS.bagMarks[shared][3].icon.point
expect("options: three icons, the third above the first", BagIcon(shared, 3) .. "," .. third[4] .. "," .. third[5], "503,-3,17")
shared.Count.shown = true; Frame()
expect("options: no room for a third above a quantity", BagIcon(shared, 2) == 502 and BagIcon(shared, 3), nil)
shared.Count.shown = false
Option("maxIcons"):SetValue(2); Option("iconSize"):SetValue(16); Frame(0.01)
expect("options: two again, and bigger", BagIcon(shared, 2) .. "," .. NS.bagMarks[shared][2].icon.width .. "," .. NS.bagMarks[shared][2].icon.point[4], "502,16,-21")
expect("options: the third is gone", BagIcon(shared, 3), nil)
Option("iconSize"):SetValue(12)
Option("bagIcons"):SetValue(false); Frame(0.01)
expect("options: off in the bags", BagIcon(tankOnly) or BagIcon(shared) or BagIcon(shared, 2), nil)
Option("bagIcons"):SetValue(true); Frame(0.01)
expect("options: on again", BagIcon(tankOnly), 501)
plain:MoveTo(0, 3); tankOnly:MoveTo(0, 4); Frame()
expect("bags: a reused button is marked for its new slot", BagIcon(plain), 501)
expect("bags: and unmarked for its old one", BagIcon(tankOnly), nil)
SETS[1].locations[1] = 0x100001
ev("BAG_UPDATE"); NextFrame(); Frame(0.01)
expect("bags: an item put on loses it", BagIcon(plain), nil)
table.remove(SETS, 1); table.remove(SETS, 2)
ev("EQUIPMENT_SETS_CHANGED"); NextFrame(); Frame(0.01)
expect("bags: down to one set, the second icon goes", BagIcon(shared) == 502 and BagIcon(shared, 2), nil)
SETS = {}
ev("EQUIPMENT_SETS_CHANGED"); NextFrame(); Frame(0.01)
expect("bags: a deleted set's icons go", BagIcon(shared) or BagIcon(shared, 2), nil)
bags:Hide()

-- And in the bank, with the bags closed.
local banked, other = BankButton(6, 20), BankButton(7, 20)
BankFrame.BankPanel.pool = { [banked] = true, [other] = true }
SETS = { { id = 11, name = "Tank", icon = 501, locations = { [1] = BankLocation(6, 20), [2] = BagLocation(1, 20) } } }
ev("EQUIPMENT_SETS_CHANGED"); NextFrame(); Frame()
expect("bank closed: nothing drawn", NS.bagMarks[banked], nil)
BANK_OPEN = true; Frame(0.01)
expect("bank: marked the moment it opens", BagIcon(banked), 501)
expect("bank: same slot of another bag isn't", BagIcon(other), nil)
Option("bagIcons"):SetValue(false); Frame(0.01)
expect("options: the bank doesn't follow the bags", BagIcon(banked), 501)
Option("bagIcons"):SetValue(true); Option("bankIcons"):SetValue(false); Frame(0.01)
expect("options: off in the bank", BagIcon(banked), nil)
Option("bankIcons"):SetValue(true)
BANK_OPEN = false
SETS = {}

-- Slash commands.
expect("no slash command", SlashCmdList.EQUIPMENTMANAGERFORGAMEPAD, nil)
expect("no chat at all", #PRINTED, 0)
expect("no errors", NS.lastError, nil)

if failures > 0 then error(failures .. " check(s) failed", 0) end
`, 'scenarios');
