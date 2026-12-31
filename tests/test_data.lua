local lu = require("luaunit")
local data = require("afml_data")

local NEW = "G\\ue4ss\\Mods\\.data"
local OLD = "G\\mods\\.data"
local MARKER = data.MARKER

-- An in-memory disk. fails["write:<path>"] / fails["read:<path>"] make that call fail; corrupt[path] makes a read of
-- that path return something else (a copy that did not match).
local function fakeDisk(files)
  local disk = { files = files, fails = {}, corrupt = {} }
  disk.fs = {
    read = function(path)
      if disk.fails["read:" .. path] or disk.files[path] == nil then
        return nil, "no such file"
      end
      return disk.corrupt[path] or disk.files[path]
    end,
    write = function(path, text)
      if disk.fails["write:" .. path] then
        return nil, "disk full"
      end
      disk.files[path] = text
      return true
    end,
    remove = function(path)
      local existed = disk.files[path] ~= nil
      disk.files[path] = nil
      return existed or nil, "no such file"
    end,
    rename = function(from, to)
      if disk.files[to] ~= nil then
        return nil, "target exists"
      end
      disk.files[to] = disk.files[from]
      disk.files[from] = nil
      return true
    end,
  }
  return disk
end

-- The names listed in a .data folder, as discover would list them from the tree.
local function area(path, disk, extraFolders)
  local names = {}
  for file in pairs(disk.files) do
    local dir, name = file:match("^(.*)\\([^\\]+)$")
    if dir == path then
      names[#names + 1] = name
    end
  end
  table.sort(names)
  return { path = path, exists = true, files = names, folders = extraFolders or {} }
end

-- newExists: nil when there is no ue4ss\Mods folder at all, else whether its .data folder exists.
local function sync(disk, newExists, oldExists, folders)
  local spec =
    { old = oldExists and area(OLD, disk, folders) or { path = OLD, exists = false, files = {}, folders = {} } }
  if newExists ~= nil then
    spec.new = newExists and area(NEW, disk) or { path = NEW, exists = false, files = {}, folders = {} }
  end
  return data.sync(spec, disk.fs)
end

local function allMessages(result)
  return table.concat(result.messages, "\n")
end

return {
  TestDataFirstMove = {
    testCopiesEverythingReplacesLeftoversAndMarksBothFolders = function()
      local disk = fakeDisk({
        [OLD .. "\\a.json"] = "A",
        [OLD .. "\\b.json.tmp"] = "B",
        [OLD .. "\\c.json.afml-copy"] = "half",
        [NEW .. "\\a.json"] = "leftover of a failed copy",
      })
      local result = sync(disk, true, true)
      lu.assertEquals(result.dir, NEW)
      lu.assertEquals(disk.files[NEW .. "\\a.json"], "A")
      lu.assertEquals(disk.files[NEW .. "\\b.json.tmp"], "B")
      lu.assertNil(disk.files[NEW .. "\\c.json.afml-copy"])
      lu.assertNil(disk.files[NEW .. "\\a.json" .. ".afml-copy"])
      lu.assertNotNil(disk.files[NEW .. "\\" .. MARKER])
      lu.assertStrContains(disk.files[OLD .. "\\" .. MARKER], NEW)
      lu.assertEquals(disk.files[OLD .. "\\a.json"], "A") -- the old files stay
      lu.assertStrContains(allMessages(result), "copied 2 data file(s)")
      -- A second start does nothing, and a file the player deleted later does not come back.
      disk.files[NEW .. "\\a.json"] = nil
      local again = sync(disk, true, true)
      lu.assertEquals(again.dir, NEW)
      lu.assertNil(disk.files[NEW .. "\\a.json"])
      lu.assertEquals(again.messages, {})
    end,

    testAFailureHalfWayUsesTheOldFolderWithNoMarker = function()
      local disk = fakeDisk({ [OLD .. "\\a.json"] = "A", [OLD .. "\\b.json"] = "B" })
      disk.fails["write:" .. NEW .. "\\b.json.afml-copy"] = true
      local result = sync(disk, true, true)
      lu.assertEquals(result.dir, OLD)
      lu.assertNil(disk.files[NEW .. "\\" .. MARKER])
      lu.assertNil(disk.files[OLD .. "\\" .. MARKER])
      lu.assertEquals(disk.files[OLD .. "\\b.json"], "B")
      lu.assertStrContains(allMessages(result), "could not copy b.json")
      lu.assertStrContains(allMessages(result), "disk full")
      lu.assertStrContains(allMessages(result), "next time")
      -- Next start, with the problem gone, finishes the job.
      disk.fails = {}
      lu.assertEquals(sync(disk, true, true).dir, NEW)
      lu.assertEquals(disk.files[NEW .. "\\b.json"], "B")
    end,

    testAFileThatVanishedOrDidNotCopyWellIsAFailure = function()
      local vanished = fakeDisk({ [OLD .. "\\a.json"] = "A" })
      vanished.fails["read:" .. OLD .. "\\a.json"] = true
      local result = sync(vanished, true, true)
      lu.assertEquals(result.dir, OLD)
      lu.assertStrContains(allMessages(result), "cannot read it")

      local corrupt = fakeDisk({ [OLD .. "\\a.json"] = "A" })
      corrupt.corrupt[NEW .. "\\a.json.afml-copy"] = "garbage"
      result = sync(corrupt, true, true)
      lu.assertEquals(result.dir, OLD)
      lu.assertStrContains(allMessages(result), "did not match")
      lu.assertNil(corrupt.files[NEW .. "\\a.json"])
      lu.assertNil(corrupt.files[NEW .. "\\a.json.afml-copy"])
    end,

    testNamesAndFoldersThatCannotBeCopiedAreNamedAndTheRestIsMoved = function()
      local disk = fakeDisk({ [OLD .. "\\a.json"] = "A", [OLD .. "\\men\195\186.json"] = "M" })
      local result = sync(disk, true, true, { "backup" })
      lu.assertEquals(result.dir, NEW)
      lu.assertEquals(disk.files[NEW .. "\\a.json"], "A")
      lu.assertNotNil(disk.files[NEW .. "\\" .. MARKER])
      lu.assertStrContains(allMessages(result), "men\195\186.json")
      lu.assertStrContains(allMessages(result), "backup (a folder)")
      lu.assertStrContains(allMessages(result), "by hand")
    end,

    testNoNewMarkerWriteMeansTheOldFolderForNow = function()
      local disk = fakeDisk({ [OLD .. "\\a.json"] = "A" })
      disk.fails["write:" .. NEW .. "\\" .. MARKER] = true
      local result = sync(disk, true, true)
      lu.assertEquals(result.dir, OLD)
      lu.assertStrContains(allMessages(result), MARKER)
    end,

    testAFailureToMarkTheOldFolderIsOnlyLogged = function()
      local disk = fakeDisk({ [OLD .. "\\a.json"] = "A" })
      disk.fails["write:" .. OLD .. "\\" .. MARKER] = true
      local result = sync(disk, true, true)
      lu.assertEquals(result.dir, NEW)
      lu.assertNotNil(disk.files[NEW .. "\\" .. MARKER])
      lu.assertStrContains(allMessages(result), "harmless")
    end,
  },

  TestDataAfterAMove = {
    testMarkerInTheNewFolderMeansNoCopy = function()
      local disk = fakeDisk({ [OLD .. "\\a.json"] = "old", [NEW .. "\\" .. MARKER] = "x" })
      local result = sync(disk, true, true)
      lu.assertEquals(result.dir, NEW)
      lu.assertNil(disk.files[NEW .. "\\a.json"])
    end,

    testMarkerOnlyInTheOldFolderCopiesJustTheMissingFiles = function()
      -- The player went back to 0.1.4 for a while (old files changed), then came back.
      local disk = fakeDisk({
        [OLD .. "\\" .. MARKER] = "x",
        [OLD .. "\\a.json"] = "older",
        [OLD .. "\\new-from-old.json"] = "N",
        [NEW .. "\\A.json"] = "newer",
      })
      local result = sync(disk, true, true)
      lu.assertEquals(result.dir, NEW)
      lu.assertEquals(disk.files[NEW .. "\\A.json"], "newer")
      lu.assertNil(disk.files[NEW .. "\\a.json"])
      lu.assertEquals(disk.files[NEW .. "\\new-from-old.json"], "N")
      lu.assertNotNil(disk.files[NEW .. "\\" .. MARKER])
    end,

    testAFailureWithTheOldMarkerKeepsTheNewFolder = function()
      local disk = fakeDisk({
        [OLD .. "\\" .. MARKER] = "x",
        [OLD .. "\\new-from-old.json"] = "N",
        [NEW .. "\\a.json"] = "newer",
      })
      disk.fails["write:" .. NEW .. "\\new-from-old.json.afml-copy"] = true
      local result = sync(disk, true, true)
      lu.assertEquals(result.dir, NEW)
      lu.assertEquals(disk.files[NEW .. "\\a.json"], "newer")
      lu.assertNil(disk.files[NEW .. "\\" .. MARKER])
      lu.assertStrContains(allMessages(result), "data in the new folder is used")
    end,
  },

  TestDataAfterDeletingUe4ss = {
    testAnEmptyNewFolderIsFilledAgainAndAFailureNeverLeavesAMix = function()
      local disk = fakeDisk({
        [OLD .. "\\" .. MARKER] = "x",
        [OLD .. "\\a.json"] = "A",
        [OLD .. "\\b.json"] = "B",
      })
      disk.fails["write:" .. NEW .. "\\b.json.afml-copy"] = true
      lu.assertEquals(sync(disk, true, true).dir, OLD)
      -- A mod saved in the old folder during that session: the next start must bring that version.
      disk.files[OLD .. "\\a.json"] = "A2"
      disk.fails = {}
      lu.assertEquals(sync(disk, true, true).dir, NEW)
      lu.assertEquals(disk.files[NEW .. "\\a.json"], "A2")
      lu.assertEquals(disk.files[NEW .. "\\b.json"], "B")
      lu.assertNotNil(disk.files[OLD .. "\\" .. MARKER])
    end,
  },

  TestDataWhichFolders = {
    testOnlyTheOldFolderExistsKeepsUsingItAndSaysHowToMove = function()
      local disk = fakeDisk({ [OLD .. "\\a.json"] = "A" })
      local result = sync(disk, false, true)
      lu.assertEquals(result.dir, OLD)
      lu.assertStrContains(allMessages(result), "G\\ue4ss\\Mods")
      lu.assertEquals(disk.files[NEW .. "\\a.json"], nil)
    end,

    testOnlyTheNewFolderExistsMarksItSoALateOldFolderNeverOverwritesIt = function()
      local disk = fakeDisk({ [NEW .. "\\a.json"] = "newer" })
      local result = sync(disk, true, false)
      lu.assertEquals(result.dir, NEW)
      lu.assertNotNil(disk.files[NEW .. "\\" .. MARKER])
      -- An old folder with data shows up later (a restored backup): nothing is overwritten.
      disk.files[OLD .. "\\a.json"] = "old"
      lu.assertEquals(sync(disk, true, true).dir, NEW)
      lu.assertEquals(disk.files[NEW .. "\\a.json"], "newer")
    end,

    testNeitherFolderExistsAsksToCreateTheNewOne = function()
      local result = sync(fakeDisk({}), false, false)
      lu.assertEquals(result.dir, NEW)
      lu.assertStrContains(allMessages(result), "does not exist")
    end,

    testWithoutTheNewModsFolderTheOldDataIsUsedAsIs = function()
      local disk = fakeDisk({ [OLD .. "\\a.json"] = "A" })
      local result = sync(disk, nil, true)
      lu.assertEquals(result.dir, OLD)
      lu.assertEquals(result.messages, {})
      lu.assertNil(disk.files[OLD .. "\\" .. MARKER])
    end,
  },
}
