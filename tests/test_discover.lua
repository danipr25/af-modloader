local lu = require("luaunit")
local discover = require("afml_discover")

local GAME = "C:\\Games\\Alchemy Factory"
local PROJECT = GAME .. "\\AlchemyFactory"
local NEW = PROJECT .. "\\Binaries\\Win64\\ue4ss\\Mods"
local OLD = GAME .. "\\mods"

-- Builds a tree node like IterateGameDirectories() does: __name, __absolute_path and __files come through a
-- metatable, so pairs() yields only the subfolders.
local function node(parentPath, name, files, children)
  local path = parentPath .. "\\" .. name
  local meta = { __name = name, __absolute_path = path, __files = {} }
  for _, fileName in ipairs(files or {}) do
    table.insert(meta.__files, { __name = fileName, __absolute_path = path .. "\\" .. fileName })
  end
  local result = setmetatable({}, { __index = meta })
  for _, child in ipairs(children or {}) do
    result[child.__name] = child
  end
  return result
end

-- The game folder as UE4SS returns it: the project folder is under the key "Game", its __name is "AlchemyFactory".
-- newMods and oldMods are lists of children of ue4ss\Mods and of <game>\mods (nil: that folder does not exist).
local function gameRoot(newMods, oldMods, extra)
  local win64Path = PROJECT .. "\\Binaries\\Win64"
  local ue4ssPath = win64Path .. "\\ue4ss"
  local ue4ssChildren = {}
  if newMods then
    ue4ssChildren[1] = node(ue4ssPath, "Mods", extra and extra.newFiles, newMods)
  end
  local project = node(GAME, "AlchemyFactory", {}, {
    node(
      PROJECT,
      "Binaries",
      {},
      { node(PROJECT .. "\\Binaries", "Win64", {}, { node(win64Path, "ue4ss", {}, ue4ssChildren) }) }
    ),
  })
  local root = node("C:\\Games", "Alchemy Factory", {}, { node(GAME, "Engine") })
  root.AlchemyFactory = nil
  root.Game = project
  if oldMods then
    root.mods = node(GAME, (extra and extra.oldName) or "mods", {}, oldMods)
  end
  return root
end

local function names(list)
  local result = {}
  for _, item in ipairs(list) do
    result[#result + 1] = item.folder
  end
  return result
end

return {
  TestDiscover = {
    testFindsModsInUe4ssModsAndIgnoresOtherPeoplesFolders = function()
      local result = discover.discover(gameRoot({
        node(NEW, "zeta", { "mod.json" }),
        node(NEW, "alpha", { "mod.json", "x.lua" }),
        node(NEW, "AFModLoader", { "enabled.txt" }),
        node(NEW, "shared"),
        node(NEW, "SomeUe4ssMod", { "enabled.txt" }),
        node(NEW, ".data", { "a.json" }),
        node(NEW, "old.disabled", { "mod.json" }),
        node(NEW, "sample-\195\177", { "mod.json" }),
      }))
      lu.assertTrue(result.ok)
      lu.assertEquals(names(result.candidates), { "alpha", "zeta" })
      lu.assertEquals(result.candidates[1].manifestPath, NEW .. "\\alpha\\mod.json")
      lu.assertEquals(result.candidates[1].place, "new")
      lu.assertEquals(result.modsDir, NEW)
      lu.assertEquals(result.data.new.path, NEW .. "\\.data")
      lu.assertTrue(result.data.new.exists)
      lu.assertEquals(result.data.new.files, { "a.json" })
      lu.assertNil(result.data.old)
      lu.assertEquals(#result.notes, 1)
      lu.assertStrContains(result.notes[1], "old.disabled")
      -- The other UE4SS mods are not named anywhere. Only a mod.json folder with a bad name is reported.
      lu.assertEquals(names(result.skipped), { "sample-\195\177" })
      lu.assertStrContains(result.skipped[1].advice, "rename")
    end,

    testModUnzippedOneLevelTooDeepIsSkippedWithAdvice = function()
      local result =
        discover.discover(gameRoot({ node(NEW, "pack", {}, { node(NEW .. "\\pack", "real-mod", { "mod.json" }) }) }))
      lu.assertEquals(result.candidates, {})
      lu.assertEquals(names(result.skipped), { "pack" })
      lu.assertStrContains(result.skipped[1].reason, "real-mod")
      lu.assertStrContains(result.skipped[1].advice, "move 'real-mod' up")
    end,

    testEnabledTxtAndModsTxtAreReportedForAfMods = function()
      local result = discover.discover(gameRoot({
        node(NEW, "Mine", { "mod.json", "enabled.txt" }),
        node(NEW, "other", { "mod.json" }),
      }, nil, { newFiles = { "Mods.txt" } }))
      lu.assertEquals(#result.notes, 1)
      lu.assertStrContains(result.notes[1], "Mine has an enabled.txt")
      lu.assertEquals(result.modsTxt, NEW .. "\\Mods.txt")
      local notes = discover.modsTxtNotes(
        "; comment\r\nCheatManagerEnablerMod : 1\r\nmine : 1\r\nother : 0\r\nghost : 1\r\nmine2 : 1 ; off\r\n",
        result.candidates
      )
      lu.assertEquals(#notes, 1)
      lu.assertStrContains(notes[1], "Mine is set to 1")
    end,

    testOldPlaceStillLoadsWithOneNote = function()
      local result = discover.discover(gameRoot({ node(NEW, "fresh", { "mod.json" }) }, {
        node(OLD, "legacy", { "mod.json" }),
        node(OLD, "legacy2", { "mod.json" }),
        node(OLD, ".data", { "legacy.json" }),
        node(OLD, "empty", { "readme.txt" }),
        node(OLD, "off.disabled", { "mod.json" }),
      }))
      lu.assertTrue(result.ok)
      lu.assertEquals(names(result.candidates), { "fresh", "mods/legacy", "mods/legacy2" })
      lu.assertEquals(result.candidates[2].place, "old")
      lu.assertEquals(result.candidates[2].dir, OLD .. "\\legacy")
      lu.assertEquals(names(result.skipped), { "mods/empty" })
      lu.assertEquals(#result.notes, 2)
      lu.assertStrContains(result.notes[1], "off.disabled")
      lu.assertStrContains(result.notes[2], "2 mod(s)")
      lu.assertStrContains(result.notes[2], NEW)
      lu.assertEquals(result.data.old.files, { "legacy.json" })
    end,

    testDisabledInNewAlsoStopsTheSameNameInOld = function()
      local result = discover.discover(gameRoot({ node(NEW, "legacy.disabled", { "mod.json" }) }, {
        node(OLD, "legacy", { "mod.json" }),
      }))
      lu.assertEquals(result.candidates, {})
      lu.assertEquals(#result.notes, 2)
      lu.assertStrContains(result.notes[2], "mods/legacy is not loaded")
    end,

    testOnlyTheOldPlaceStillLoadsAndSaysToReinstall = function()
      local result = discover.discover(gameRoot(nil, { node(OLD, "legacy", { "mod.json" }) }))
      lu.assertTrue(result.ok)
      lu.assertEquals(names(result.candidates), { "mods/legacy" })
      lu.assertNil(result.data.new)
      lu.assertEquals(result.modsDir, OLD)
      lu.assertStrContains(result.notes[1], "ue4ss\\Mods")
      lu.assertStrContains(result.notes[1], "Reinstall")
    end,

    testModsFolderCaseIsIgnoredWithANote = function()
      local result = discover.discover(gameRoot({}, {}, { oldName = "Mods" }))
      lu.assertTrue(result.ok)
      lu.assertStrContains(result.notes[1], "'Mods', expected 'mods'")
    end,

    testNoModsFolderAtAllIsAnError = function()
      local result = discover.discover(gameRoot(nil, nil))
      lu.assertFalse(result.ok)
      lu.assertStrContains(result.error, NEW)
      lu.assertStrContains(result.error, "reinstall")
      lu.assertFalse(discover.discover(nil).ok)
    end,

    testNonAsciiGamePathIsAnError = function()
      local result = discover.discover(node("C:\\Juegos", "Alquimia \195\177"))
      lu.assertFalse(result.ok)
      lu.assertStrContains(result.error, "plain letters")
    end,
  },
}
