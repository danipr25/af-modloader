-- Decides which ".data" folder the mods use, and moves the data from the old place (<game>\mods\.data, used by
-- 0.1.4 and earlier) to the new one (ue4ss\Mods\.data). Pure logic: the file functions are passed in, so every
-- rule and failure is tested without the game. Lua cannot create folders, so the new folder must already exist
-- (the installer creates it).
--
-- Rules, when both .data folders exist (marker = the file af-modloader-data-moved.txt):
--   marker in the new folder           -> use the new folder, copy nothing.
--   no new marker, marker in the old   -> the move was done once: copy only the files missing in the new folder.
--   neither marker                     -> first move: copy every file, replacing what is there (a failed attempt).
-- If the old folder has the marker but the new one has no data (ue4ss was deleted and installed again), the old marker
-- is dropped first, so this counts as a first move: a failed copy must not let a mod start an empty record.
-- A failure uses the old folder for this session (the new one in the "marker in the old" case) and tries again at
-- the next start. Old files are never deleted.
local data = {}

data.MARKER = "af-modloader-data-moved.txt"
local COPY_SUFFIX = ".afml-copy"

local function hasNonAscii(text)
  return text:find("[\128-\255]") ~= nil
end

local function lowerSet(names)
  local set = {}
  for _, name in ipairs(names or {}) do
    set[name:lower()] = true
  end
  return set
end

local function isMarker(name)
  return name:lower() == data.MARKER
end

local function isCopyTemp(name)
  return name:lower():sub(-#COPY_SUFFIX) == COPY_SUFFIX
end

-- Copies one file: temporary file, read back and compare, then replace. Returns true, or false and a reason.
local function copyFile(fs, from, to)
  local text, readProblem = fs.read(from)
  if not text then
    return false, "cannot read it (" .. tostring(readProblem) .. ")"
  end
  local temp = to .. COPY_SUFFIX
  local written, writeProblem = fs.write(temp, text)
  if not written then
    fs.remove(temp)
    return false, "cannot write it (" .. tostring(writeProblem) .. ")"
  end
  if fs.read(temp) ~= text then
    fs.remove(temp)
    return false, "the copy did not match the original"
  end
  fs.remove(to) -- rename does not replace a file on Windows. A missing target is fine.
  local renamed, renameProblem = fs.rename(temp, to)
  if not renamed then
    fs.remove(temp)
    return false, "cannot replace the file (" .. tostring(renameProblem) .. ")"
  end
  return true
end

-- spec.new / spec.old: nil when that mods folder does not exist, else { path, exists, files, folders }:
-- the .data path, whether the folder exists, and the names of the files and subfolders in it.
-- fs: read(path), write(path, text), remove(path), rename(from, to). The last three return true, or nil and a
-- message, like io and os do.
-- Returns { dir = the folder to use, messages = lines for the log }.
function data.sync(spec, fs)
  local new, old = spec.new, spec.old
  local messages = {}
  local function say(text)
    messages[#messages + 1] = text
  end
  local function result(dir)
    return { dir = dir, messages = messages }
  end

  if not new then
    return result(old.path)
  end
  local oldHasData = old ~= nil and old.exists
  local newMarker = new.exists and lowerSet(new.files)[data.MARKER] or false

  if not new.exists then
    if oldHasData then
      say(
        "mod data is still read from "
          .. old.path
          .. ". To move it to the new place, create an empty folder named .data in "
          .. (new.path:gsub("[/\\]%.data$", ""))
          .. ", then start the game again"
      )
      return result(old.path)
    end
    say(
      "the folder "
        .. new.path
        .. " does not exist: create it (an empty folder named .data), or reinstall AF Mod Loader"
    )
    return result(new.path)
  end

  if not oldHasData then
    -- Nothing to bring over. The marker keeps an old folder that shows up later from overwriting newer data.
    if not newMarker then
      local ok =
        fs.write(new.path .. "\\" .. data.MARKER, "AF Mod Loader keeps the data of your AF mods in this folder.\n")
      if not ok then
        say("could not write " .. data.MARKER .. " in " .. new.path .. ". This is harmless")
      end
    end
    return result(new.path)
  end

  if newMarker then
    return result(new.path)
  end

  local oldMarker = lowerSet(old.files)[data.MARKER] or false
  local present = lowerSet(new.files)
  if oldMarker then
    local newHasData = false
    for _, name in ipairs(new.files) do
      newHasData = newHasData or not (isMarker(name) or isCopyTemp(name))
    end
    if not newHasData and fs.remove(old.path .. "\\" .. data.MARKER) then
      oldMarker = false
    end
  end

  -- What can be copied, and what the player must move by hand.
  local toCopy, byHand = {}, {}
  for _, name in ipairs(old.files) do
    -- Our own files (markers, copies in progress) are not data.
    if not (isMarker(name) or isCopyTemp(name)) then
      if hasNonAscii(name) then
        byHand[#byHand + 1] = name .. " (the name has letters the game cannot read in file paths)"
      elseif not (oldMarker and present[name:lower()]) then
        toCopy[#toCopy + 1] = name
      end
    end
  end
  for _, name in ipairs(old.folders or {}) do
    byHand[#byHand + 1] = name .. " (a folder)"
  end

  -- Keep the new folder when the old one was already moved once: what is in the new one is the newer data.
  local fallback = oldMarker and new.path or old.path
  for _, name in ipairs(toCopy) do
    local ok, reason = copyFile(fs, old.path .. "\\" .. name, new.path .. "\\" .. name)
    if not ok then
      say(
        "could not copy "
          .. name
          .. " from "
          .. old.path
          .. " to "
          .. new.path
          .. ": "
          .. reason
          .. ". Nothing was lost: "
          .. (oldMarker and "the data in the new folder is used" or "the old folder is used for now")
          .. " and the copy is tried again next time the game starts. If it keeps failing, copy the folder by hand"
      )
      return result(fallback)
    end
  end

  for _, item in ipairs(byHand) do
    say("could not copy " .. item .. " from " .. old.path .. ": move it to " .. new.path .. " by hand")
  end
  local text = "AF Mod Loader moved the data of your AF mods from " .. old.path .. " to " .. new.path .. ".\n"
  local ok, problem = fs.write(new.path .. "\\" .. data.MARKER, text)
  if not ok then
    -- Without the marker the next start copies again: harmless, nothing is lost.
    say("copied the data but could not write " .. data.MARKER .. " in " .. new.path .. " (" .. tostring(problem) .. ")")
    return result(fallback)
  end
  if not oldMarker then
    local oldText = "The data of your AF mods lives in "
      .. new.path
      .. " now. The files here are an old copy that nothing reads now, unless you go back to AF Mod Loader 0.1.4.\n"
    local wrote, oldProblem = fs.write(old.path .. "\\" .. data.MARKER, oldText)
    if not wrote then
      say(
        "could not write " .. data.MARKER .. " in " .. old.path .. " (" .. tostring(oldProblem) .. "). This is harmless"
      )
    end
  end
  if #toCopy == 0 then
    return result(new.path)
  end
  say(
    "copied "
      .. #toCopy
      .. " data file(s) from "
      .. old.path
      .. " to "
      .. new.path
      .. ". The old files were left in place"
  )
  return result(new.path)
end

return data
