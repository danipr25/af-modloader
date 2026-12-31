-- Finds the mod folders. AF mods live in UE4SS's Mods folder (<game>\AlchemyFactory\Binaries\Win64\ue4ss\Mods, the
-- new place). The folder <game>\mods that 0.1.4 and earlier used (the old place) is still read, so nobody loses a mod.
-- Pure logic: it works on the directory tree that UE4SS's IterateGameDirectories() returns (each folder has __name,
-- __absolute_path and __files), so it can be tested without the game. Nothing is read from disk here.
local discover = {}

local NEW_NAME = "ue4ss\\Mods"

local function hasNonAscii(text)
  return text:find("[\128-\255]") ~= nil
end

-- Subfolders of a tree node. __files is served through a metatable, so pairs() yields only real subfolders.
local function subfolders(node)
  local list = {}
  for _, value in pairs(node) do
    if type(value) == "table" and type(value.__name) == "string" then
      list[#list + 1] = value
    end
  end
  table.sort(list, function(a, b)
    return a.__name < b.__name
  end)
  return list
end

local function childNamed(node, name)
  for _, folder in ipairs(subfolders(node)) do
    if folder.__name:lower() == name then
      return folder
    end
  end
end

local function findFile(folder, name)
  for _, file in ipairs(folder.__files or {}) do
    if type(file.__name) == "string" and file.__name:lower() == name then
      return file.__absolute_path
    end
  end
end

local function findManifest(folder)
  return findFile(folder, "mod.json")
end

local function fileNames(folder)
  local names = {}
  for _, file in ipairs(folder.__files or {}) do
    if type(file.__name) == "string" then
      names[#names + 1] = file.__name
    end
  end
  return names
end

-- What afml_data needs to know about a mods folder's ".data" folder.
local function dataArea(modsFolder)
  local area = { path = modsFolder.__absolute_path .. "\\.data", exists = false, files = {}, folders = {} }
  local folder = childNamed(modsFolder, ".data")
  if folder then
    area.exists = true
    area.files = fileNames(folder)
    for _, sub in ipairs(subfolders(folder)) do
      area.folders[#area.folders + 1] = sub.__name
    end
  end
  return area
end

-- Why a folder in the OLD place is not a candidate, with what to do (or nil), or a note to show the player.
local function classifyOld(folder)
  local name = folder.__name
  if name:sub(1, 1) == "." then -- .data and similar loader folders
    return nil, nil
  elseif name:lower():sub(-9) == ".disabled" then
    return nil, nil, name .. " is disabled. Remove '.disabled' from the folder name to turn it on"
  elseif hasNonAscii(name) then
    return "the folder name has letters the game can't read in file paths (like ñ or accents)",
      "rename the folder to plain letters and numbers"
  elseif not findManifest(folder) then
    return "there is no mod.json in this folder, so it is not a mod", "add a mod.json, or move this folder out of mods"
  end
end

-- Same for the NEW place, which UE4SS's own mods share: a folder without mod.json belongs to someone else and is
-- ignored without a word, unless a folder inside it has the mod.json (a zip extracted one level too deep).
local function classifyNew(folder)
  local name = folder.__name
  if name:sub(1, 1) == "." then
    return nil, nil
  elseif not findManifest(folder) then
    for _, inner in ipairs(subfolders(folder)) do
      if findManifest(inner) then
        return "there is no mod.json here, but there is one in the folder '"
          .. inner.__name
          .. "' inside it (the mod was probably unzipped one level too deep)",
          "move '" .. inner.__name .. "' up into " .. NEW_NAME .. " and delete this folder"
      end
    end
    return nil, nil
  elseif name:lower():sub(-9) == ".disabled" then
    return nil, nil, name .. " is disabled. Remove '.disabled' from the folder name to turn it on"
  elseif hasNonAscii(name) then
    return "the folder name has letters the game can't read in file paths (like ñ or accents)",
      "rename the folder to plain letters and numbers"
  end
end

-- root: the node returned by IterateGameDirectories(), or nil when UE4SS could not find it.
-- Returns { ok = false, error } or { ok = true, modsDir, candidates, skipped, notes, data, modsTxt }.
-- candidates are { folder, dir, manifestPath, place } sorted by place (new first) and folder name; place is "new" or
-- "old", and folder is the name shown to the player (the old place adds "mods/"). skipped are { folder, reason,
-- advice }; notes are plain messages for the log. data is { new, old } for afml_data.sync. modsTxt is the path of
-- UE4SS's mods.txt in the new place, or nil.
function discover.discover(root)
  if type(root) ~= "table" or type(root.__absolute_path) ~= "string" then
    return { ok = false, error = "could not find the game folder, so no mods were loaded" }
  end
  local rootPath = root.__absolute_path:gsub("[/\\]+$", "")
  if hasNonAscii(rootPath) then
    return {
      ok = false,
      error = 'the game folder path "'
        .. rootPath
        .. '" has letters outside plain English (like accents). AF mods cannot read files there.'
        .. " Move the game to a folder with plain letters and numbers only, then start it again",
    }
  end

  -- The new place: the project folder is the table key "Game" (its __name is "AlchemyFactory").
  local project = type(root.Game) == "table" and root.Game or nil
  local newFolder = project
  for _, name in ipairs({ "binaries", "win64", "ue4ss", "mods" }) do
    newFolder = newFolder and childNamed(newFolder, name)
  end
  -- The old place.
  local oldFolder, notes = nil, {}
  for _, folder in ipairs(subfolders(root)) do
    if folder.__name:lower() == "mods" then
      oldFolder = folder
      if folder.__name ~= "mods" then
        notes[#notes + 1] = "found '" .. folder.__name .. "', expected 'mods'. Using it anyway"
      end
      break
    end
  end

  if not newFolder and not oldFolder then
    return {
      ok = false,
      error = "the Mods folder was not found at "
        .. rootPath
        .. "\\"
        .. ((project and project.__name) or "AlchemyFactory")
        .. "\\Binaries\\Win64\\"
        .. NEW_NAME
        .. ": create it (and a .data folder in it), or reinstall AF Mod Loader",
    }
  end
  if not newFolder then
    notes[#notes + 1] = "the folder "
      .. NEW_NAME
      .. " was not found, so mods are loaded from "
      .. oldFolder.__absolute_path
      .. " only. Reinstall AF Mod Loader to fix it"
  end

  local candidates, skipped = {}, {}
  local disabledInNew = {} -- lowercase "<name>" of every "<name>.disabled" in the new place
  if newFolder then
    for _, folder in ipairs(subfolders(newFolder)) do
      local reason, advice, note = classifyNew(folder)
      local lower = folder.__name:lower()
      if reason then
        skipped[#skipped + 1] = { folder = folder.__name, reason = reason, advice = advice }
      elseif note then
        notes[#notes + 1] = note
        disabledInNew[lower:sub(1, -10)] = true
      elseif folder.__name:sub(1, 1) ~= "." and findManifest(folder) then
        candidates[#candidates + 1] = {
          folder = folder.__name,
          dir = folder.__absolute_path,
          manifestPath = findManifest(folder),
          place = "new",
        }
        if findFile(folder, "enabled.txt") then
          notes[#notes + 1] = folder.__name
            .. " has an enabled.txt file: delete it. AF Mod Loader starts AF mods itself, and UE4SS would start it too"
        end
      end
    end
  end

  if oldFolder then
    local oldCount = 0
    for _, folder in ipairs(subfolders(oldFolder)) do
      local reason, advice, note = classifyOld(folder)
      if reason then
        skipped[#skipped + 1] = { folder = "mods/" .. folder.__name, reason = reason, advice = advice }
      elseif note then
        notes[#notes + 1] = note
      elseif folder.__name:sub(1, 1) ~= "." then
        if disabledInNew[folder.__name:lower()] then
          notes[#notes + 1] = "mods/"
            .. folder.__name
            .. " is not loaded: "
            .. NEW_NAME
            .. "\\"
            .. folder.__name
            .. ".disabled turns it off"
        else
          oldCount = oldCount + 1
          candidates[#candidates + 1] = {
            folder = "mods/" .. folder.__name,
            dir = folder.__absolute_path,
            manifestPath = findManifest(folder),
            place = "old",
          }
        end
      end
    end
    if oldCount > 0 and newFolder then
      notes[#notes + 1] = oldCount
        .. " mod(s) are in "
        .. oldFolder.__absolute_path
        .. ", the folder AF Mod Loader 0.1.4 used. They still load, but move them to "
        .. newFolder.__absolute_path
    end
  end

  return {
    ok = true,
    modsDir = (newFolder or oldFolder).__absolute_path,
    candidates = candidates,
    skipped = skipped,
    notes = notes,
    data = {
      new = newFolder and dataArea(newFolder) or nil,
      old = oldFolder and dataArea(oldFolder) or nil,
    },
    modsTxt = newFolder and findFile(newFolder, "mods.txt") or nil,
  }
end

-- UE4SS's mods.txt lists "Name : 1" to start a mod. Returns the notes for the new-place candidates set to 1 there.
function discover.modsTxtNotes(text, candidates)
  local enabled = {}
  for line in text:gmatch("[^\r\n]+") do
    -- Like UE4SS: a line with ";" anywhere is a comment, and a value that starts with 1 is on.
    local name = not line:find(";", 1, true) and line:match("^%s*([^:%s][^:]-)%s*:%s*1")
    if name then
      enabled[name:lower()] = true
    end
  end
  local notes = {}
  for _, candidate in ipairs(candidates) do
    if candidate.place == "new" and enabled[candidate.folder:lower()] then
      notes[#notes + 1] = candidate.folder
        .. " is set to 1 in "
        .. NEW_NAME
        .. "\\mods.txt: change it to 0 or delete that line. AF Mod Loader already starts AF mods"
    end
  end
  return notes
end

return discover
