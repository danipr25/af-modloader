# Mod format

What an AF mod looks like and what the loader gives it. This is a contract with every mod author: changes are versioned through `schemaVersion`, and older mods keep working or fail with a clear message.

Loader 0.1.0, `schemaVersion` 1, game 1.1.5023, UE4SS 1181.

Verified in game with the sample mods in `tests/fixtures/mods/`: loading in dependency order, `AF.log`, local `require` (two mods with their own `util.lua`), `AF.require`, a dependency cycle, a `.disabled` folder, a non-ASCII folder name, a broken `mod.json`, writing and reading a JSON file in `AF.dataDir`, and the `ModRef` block. The rest of this page is covered by the loader's unit tests, except where a line says "not yet tested in game". **Not yet tested in game:** everything about mods living in `ue4ss\Mods` (found through the `Game` key of `IterateGameDirectories()`, which was verified on its own), reading the old `<game folder>\mods` folder next to it, and the move of the data folder. The earlier checks above were made with mods in `<game folder>\mods`.

## Where mods go

```
<game folder>\AlchemyFactory\Binaries\Win64\ue4ss\Mods\    UE4SS's own Mods folder
├─ .data\               shared data folder (AF.dataDir)
├─ AFModLoader\         the loader (not a mod, no mod.json)
├─ shared\              UE4SS's shared modules
├─ my-mod\
│  ├─ mod.json
│  └─ scripts\
│     ├─ main.lua       entrypoint
│     └─ util.lua       local module: require("util")
└─ old-mod.disabled\    not loaded
```

`<game folder>` is the folder Steam installs the game in, for example `C:\Program Files (x86)\Steam\steamapps\common\Alchemy Factory`. The `ue4ss\Mods\.data` folder is created by the installer, or by hand with a manual install (see the README).

- Each mod is one folder in `ue4ss\Mods`. The folder name doesn't have to match the mod id.
- UE4SS's own mods live in the same folder. A folder without `mod.json` is not an AF mod and is ignored without a message, so other people's UE4SS mods and `shared` do not clutter the log. The one exception is a folder with no `mod.json` that has a folder with one inside (a mod unzipped one level too deep): it is skipped with "move it up".
- A folder ending in `.disabled` that has a `mod.json` is not loaded; the log says how to turn it back on.
- Folders starting with `.` (like `.data`) belong to the loader and are never loaded as mods.
- Do not add an `enabled.txt` to an AF mod, and do not set an AF mod to `1` in `ue4ss\Mods\mods.txt`: the loader starts AF mods itself and UE4SS would start them a second time. The loader warns in the log, and never edits those files.
- **The old folder.** Up to 0.1.4, mods went in `<game folder>\mods`. That folder is still read, after `ue4ss\Mods`, and the log asks the player to move the mods. A mod shown as `mods/<name>` in the log or in an error trace is from there; one in `ue4ss\Mods` is shown as `<name>`. If the same id is in both places, the `ue4ss\Mods` one loads and the old one is skipped with a note. A `<name>.disabled` folder in `ue4ss\Mods` also stops the folder `<name>` in the old place. Folders there without `mod.json` are skipped with a message, as before.
- Only UE4SS's default `ue4ss\Mods` is supported: a custom `ModsFolderPath` in `UE4SS-settings.ini` is not.
- Folder names, and the path to the game, must use plain letters, digits and symbols (ASCII). UE4SS's Lua can't open files under paths with letters like `ñ` or accents. A mod folder named that way is skipped with "rename the folder"; if the game folder itself has them, no mod loads and the log says so.
- The loader matches the folder names (`ue4ss`, `Mods`, and the old `mods`) without caring about case.

## mod.json

```json
{
  "schemaVersion": 1,
  "id": "my-mod",
  "version": "1.0.0",
  "name": "My Mod",
  "description": "What it does, in one line.",
  "authors": ["Your Name"],
  "license": "MIT",
  "source": "https://github.com/you/my-mod",
  "entrypoint": "scripts/main.lua",
  "depends": { "af-modloader": ">=0.1.0" }
}
```

UTF-8, with or without a BOM.

| Field | Required | Rules |
|---|---|---|
| `schemaVersion` | yes | The whole number `1`. A higher number means the mod needs a newer loader, and the log says so. |
| `id` | yes | 2 to 64 characters: lowercase letters, digits, `-` and `_`, starting with a letter. Unique among installed mods: if two folders share an id, neither loads. `af-modloader` is reserved. |
| `version` | yes | `MAJOR.MINOR.PATCH`, three numbers without leading zeros, like `1.2.3`. No `-beta` or `+build` suffix. |
| `name` | yes | Non-empty text, shown in the log. Spaces around it are trimmed. |
| `description`, `license`, `source` | no | Text. |
| `authors` | no | List of names. |
| `entrypoint` | no | Relative path to a `.lua` file inside the mod folder. Default `scripts/main.lua`. No `..`, drive letters or absolute paths. |
| `depends` | no | Object mapping a mod id to a version range. Each key is a valid mod id or `af-modloader`; a mod cannot list itself. |

Unknown fields give a warning in the log and are ignored.

### Version ranges

A range is `*` on its own (any version), an exact version like `1.2.3`, or comparators separated by spaces, all of which must match. Each comparator is an operator directly followed by a version: `>=1.2.0`, `>=1.2.0 <2.0.0`, `=1.0.0`. Operators: `>=`, `>`, `<=`, `<`, `=`. No `^`, `~`, `||` or hyphen ranges, and no space between the operator and the version.

`af-modloader` can be listed in `depends` to require a loader version; it is always present.

## Load order and skipped mods

A mod loads after all its dependencies. Among the mods whose dependencies have already loaded, the loader always takes the one whose id sorts first (byte order). For example, a mod `a` that depends on `z` loads after both `b` and `z`.

A mod is skipped, with the reason and what to do in the log summary, when:

| Case | What the player is told |
|---|---|
| `mod.json` is not valid or breaks a rule above | the problem, then "fix the mod.json, or ask the mod author" |
| the folder has no `mod.json` | "add a mod.json, or move this folder out of mods" (only for folders in the old `<game folder>\mods`; in `ue4ss\Mods` a folder without `mod.json` is ignored) |
| the folder name is not plain ASCII | "rename the folder to plain letters and numbers" |
| a dependency is not installed | "install `<id>`" |
| a dependency has the wrong version | "update `<id>` (needs `<range>`, found `<version>`)" |
| a dependency was skipped or failed | "fix `<id>` first" |
| mods depend on each other in a circle | the cycle, then "ask the mod authors to remove the circular dependency" |
| two folders have the same id | "keep only one of these folders" |
| the entrypoint is missing, has a syntax error or raised an error | the first line of the error (the full trace is logged above it), then "check the messages above, or ask the mod author". The mod may be partly loaded: anything it registered before the error stays. |

## When the entrypoint runs

All mods run once, in order, when UE4SS starts the loader. That is **before any game world exists**: there is no game state, no player and no save yet. (According to the UE4SS source it also runs on UE4SS's own thread, not the game thread.)

So the entrypoint only sets things up: register hooks (`RegisterHook`, `NotifyOnNewObject`, `RegisterInitGameStatePostHook`, key binds) and do game work inside them, or inside `ExecuteInGameThread`. Note that `RegisterInitGameStatePostHook` fires more than once (for the main menu, then for the loaded save).

## The environment

Each mod runs in its own Lua environment. A global set by one mod is not visible to others: `_G` is the mod's own environment, and `load` without an environment uses it too. Every UE4SS function and the Lua standard library are readable as usual.

The isolation has limits; it keeps mods from clashing by accident, it is not a security boundary:

- The standard library tables (`string`, `table`, `math`, `package`...) are shared: changing them affects every mod.
- `dofile` and `loadfile` are not redirected and run in the real global environment.
- Shared modules from UE4SS's `Mods/shared` folder run in the real global environment and are shared by everything that uses them.

### require

`require("name")` loads `name.lua` from the folder that holds the entrypoint (`scripts/` by default). Dots are folders: `require("lib.util")` loads `scripts/lib/util.lua`.

- Each mod has its own modules: two mods can both have a `util.lua` without clashing.
- Names may use letters, digits, `_`, `-`, `.` and `/`. `..`, backslashes, drive letters and names starting or ending with `.` or `/` are refused.
- `main` and names starting with `afml_` are refused: they are the loader's own files.
- A name not found in the mod is passed to UE4SS's own `require`, which looks in the loader's `Scripts` folder and then in `Mods/shared` (for example `UEHelpers`). Not yet tested in game.
- A module that requires itself, directly or through others, raises "circular require".

### Blocked UE4SS functions

These act on the UE4SS mod that runs the loader, so they would affect every AF mod. Calling them raises an error that says so:

`ModRef`, `RestartCurrentMod`, `UninstallCurrentMod`, `RestartMod`, `UninstallMod`, `ClearAllDelayedActions`.

Blocking `ModRef` also removes `ModRef:SetSharedVariable` and `ModRef:GetSharedVariable`. For code that must run on unload, use `AF.onUnload`.

### The AF table

| Member | What it is |
|---|---|
| `AF.modId` | This mod's id. |
| `AF.modDir` | Absolute path of this mod's folder. |
| `AF.dataDir` | Absolute path of `ue4ss\Mods\.data`, without a trailing `\` (it is the old `<game folder>\mods\.data` only when the new one cannot be used yet). See below. |
| `AF.loaderVersion` | The loader version, like `0.1.0`. |
| `AF.log(message)` | Writes `[<modId>] message` as one line in `UE4SS.log`. Use it instead of `print`, which adds no newline. |
| `AF.json` | JSON functions: `AF.json.encode(value)` returns text, `AF.json.decode(text)` returns a value and raises on invalid JSON. Provided by the loader (rxi's json.lua). |
| `AF.require(id)` | What the mod `id` returned from its entrypoint: `{}` if it returned nothing, otherwise the value as is (even `false`). Every dependent gets the same value, so changes to a returned table are shared. Only ids listed in this mod's `depends`, or `af-modloader`, which returns `{ version = "0.1.0" }`. |
| `AF.onUnload(fn)` | Registers `fn` to run when UE4SS reloads or restarts its mods. Handlers run in reverse order of registration; an error in one is logged and the rest still run. **It does not run when the game closes**: save data when it changes, not on unload. Not yet tested in game. |

Example. Its `mod.json` must list `"other-mod"` in `depends`:

```lua
local other = AF.require("other-mod")
local util = require("util")

RegisterInitGameStatePostHook(function()
  AF.log("a game state is ready")
end)

return { greet = function() return "hello from " .. AF.modId end }
```

### Data files

Mods may keep their own files in `AF.dataDir`, the folder `ue4ss\Mods\.data`. It is shared by every mod and is meant to survive updating or replacing a mod folder.

- Only files, directly in that folder: mods cannot create subfolders (Lua has no way to make folders).
- Name every file after the mod id, `<modId>.json` or `<modId>-<something>`, so mods never overwrite each other's files.
- Build paths as `AF.dataDir .. "\\" .. AF.modId .. ".json"`.
- Write a file again whenever its data changes; don't wait for `AF.onUnload`.
- Handle a failed `io.open` (for example a missing `.data` folder) with a log message instead of an error.
- **Moving from 0.1.4.** The first time the loader starts with `ue4ss\Mods\.data` present and `<game folder>\mods\.data` holding files, it copies every file across (through a temporary `<name>.afml-copy` file that is read back and compared, then renamed) and writes `af-modloader-data-moved.txt` in both folders. Old files are never deleted. If anything fails, `AF.dataDir` is the old folder for that session and the copy is retried at the next start, so a mod never sees a mix of the two. Once the new folder has the marker it is the only one used. If only the old folder has the marker (someone deleted `ue4ss`), the files missing in the new folder are copied again and none is replaced; if one of those copies fails and the new folder already had data, the new folder is still the one used. Files with non-ASCII names and subfolders are not copied: the log names them. Mods should ignore the `af-modloader-data-moved.txt` file and any `.afml-copy` file.

```lua
local path = AF.dataDir .. "\\" .. AF.modId .. ".json"
local file, problem = io.open(path, "wb")
if file then
  file:write(AF.json.encode({ count = 3 }))
  file:close()
else
  AF.log("could not save " .. path .. ": " .. tostring(problem))
end
```
