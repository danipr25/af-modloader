# Changelog

All notable changes to AF Mod Loader. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/). While the version is 0.x, a new minor version may break mods and says how here.

## [0.1.5] - 2026-12-31

Mods now go in UE4SS's own `Mods` folder, `<game>\AlchemyFactory\Binaries\Win64\ue4ss\Mods`, instead of `<game>\mods`. Mods and data from 0.1.4 keep working where they are. Tools that read `<game>\mods\.data` directly must look in `ue4ss\Mods\.data`.

- The loader loads mods from `ue4ss\Mods`. The folders there that are not AF mods (other people's UE4SS mods, `shared`) are ignored without a message. A mod unzipped one level too deep is reported with what to do.
- The old `<game>\mods` folder is still read, so mods left there keep loading. The log asks to move them. If a mod has the same id in both places, the one in `ue4ss\Mods` loads. A `<name>.disabled` folder in `ue4ss\Mods` also turns off `<name>` in the old folder.
- The data folder moves to `ue4ss\Mods\.data`. The first time the game starts, the files in `<game>\mods\.data` are copied there and the old ones stay. A marker file, `af-modloader-data-moved.txt`, is written in both folders so the copy is not repeated. If you delete `ue4ss` and install again, the files missing in the new folder are copied from the old one. If the copy fails, that session keeps using the old folder and the log says what to do. Files with accents in the name and subfolders are not copied: the log lists them. If you go back to 0.1.4, the mods in `ue4ss\Mods` do not load there, and the progress made in between is not picked up when you return.
- The log warns about an AF mod that has an `enabled.txt` or is set to `1` in `ue4ss\Mods\mods.txt`: UE4SS would start it a second time. The loader never edits those files.
- The installer creates `ue4ss\Mods\.data` instead of `<game>\mods`, and never touches the old folder. The Open Mods folder button opens `ue4ss\Mods`. If the old folder still has mods, the installer says they still load and where to move them.
- Remove keeps `ue4ss\Mods` with your mods and `.data`. Every message that tells you to delete the `ue4ss` folder by hand now says to copy your mods and `.data` out first.
- Manual install: create `ue4ss\Mods\.data` yourself. A custom `ModsFolderPath` in `UE4SS-settings.ini` is not supported for AF mods.
- `scripts/dev-install.lua` puts the samples in `ue4ss\Mods` and removes them from both places.

## [0.1.4] - 2026-10-24

- Releases also include `AFModLoader-<version>.zip`, the loader folder alone, for players who already have UE4SS. The README explains the manual install.
- When the `mods` folder is missing, the loader's log line now says to create it (or reinstall).

## [0.1.1] - 2026-10-23

- Installer window redesigned: app icon and name, status icon with a Check again link, one line of progress with the current step (downloading, checking, writing files), and a short result message with what to do next.
- The main button now says Install, Update to X.Y.Z or Reinstall depending on what is installed.
- New buttons to open the mods folder and the game folder, and a "What gets installed" list in the window.
- The window scales with Windows display scaling and has its own icon.
- New look that follows Windows light and dark mode (and high contrast), with a header and footer, a status card and the standard Windows folder picker. The installer reads the Windows `AppsUseLightTheme` setting for this; it still writes nothing to the registry.
- Remove asks for confirmation inside the window instead of a pop-up. Open mods folder is always available.
- Fixed: the installer could look at the game folder while an install or removal was running.

## [0.1.0] - 2026-10-23

First public release.

- Installer for Windows. It finds Alchemy Factory in your Steam libraries, downloads UE4SS from its official GitHub release, checks it against a pinned SHA-256, installs it with the loader and creates the `mods` folder.
- Loader that runs with the game and loads every mod in `<game>\mods`, one folder per mod, in dependency order.
- Mod manifest (`mod.json`, `schemaVersion` 1) with version ranges for dependencies. A mod that is broken, or whose dependencies are missing or too old, is skipped with a plain message in the UE4SS log, and the others still load.
- Remove in the installer deletes only what it installed and keeps your mods.
- No telemetry. The only network access is the UE4SS download.
