# AF Mod Loader

A mod loader for **Alchemy Factory**. Install it once, then put mods in UE4SS's `Mods` folder (`<game>\AlchemyFactory\Binaries\Win64\ue4ss\Mods`) and start the game from Steam as usual. It runs on [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS) (MIT), which the installer downloads from its official GitHub release. UE4SS is not included in this repository.

Unofficial fan project. Alchemy Factory belongs to its developers. Status: version 0.1.4. See the [changelog](CHANGELOG.md).

## Install

1. Download `AFModLoader-Installer-<version>.exe` from [Releases](https://github.com/danipr25/af-modloader/releases) and close the game.
2. Run it. It finds the game in your Steam libraries, or you pick the folder with `...`.
3. Click **Install**. It downloads UE4SS, checks its SHA-256 (it shows the URL and the hash first), installs the loader and creates `ue4ss\Mods\.data` (where mods keep their data).
4. Put mods in `<game>\AlchemyFactory\Binaries\Win64\ue4ss\Mods`, one folder per mod. The installer's **Open Mods folder** button opens it.

Every release lists the SHA-256 of its files in `SHA256SUMS.txt`, and GitHub Actions builds the files and attests them. To check a download, run `Get-FileHash -Algorithm SHA256 <file>` and compare, or use the [GitHub CLI](https://cli.github.com/):

```
gh attestation verify <file> --repo danipr25/af-modloader --signer-workflow danipr25/af-modloader/.github/workflows/release.yml
```

To uninstall, run the installer again and click **Remove**. It deletes only what it installed and keeps `ue4ss\Mods` with your mods and their data. If you delete the `ue4ss` folder by hand instead, first copy your mods and the `.data` folder out of `ue4ss\Mods`.

### Coming from 0.1.4 or earlier (the `<game>\mods` folder)

Up to 0.1.4 mods went in `<game>\mods`. That folder is still read: the mods in it load as before, and the log says so, but move them to `ue4ss\Mods` when you can. Nothing is deleted or moved for you. If a mod has the same id in both places, the one in `ue4ss\Mods` loads and the old one is skipped (the log says which).

The data the mods keep (`<game>\mods\.data`) is copied to `ue4ss\Mods\.data` the first time the game starts, and the old files stay where they are. The loader marks the move with a file called `af-modloader-data-moved.txt` in both `.data` folders. If the copy fails for any reason, that session keeps using the old folder, the log says what failed and the copy is tried again next time. Files with accents in the name and subfolders cannot be copied: the log lists them so you can move them by hand. If you go back to 0.1.4, it only loads mods from `<game>\mods` and uses `<game>\mods\.data` again, and what the mods saved in between is not picked up when you return.

Two things UE4SS does with its own `Mods` folder that matter for AF mods: do not put an `enabled.txt` in an AF mod (the loader starts it, and UE4SS would start it too), and do not give an AF mod a line set to `1` in `ue4ss\Mods\mods.txt`. The loader never edits those files and warns in the log when it sees either. A custom `ModsFolderPath` in `UE4SS-settings.ini` is not supported for AF mods.

### Manual install (UE4SS already installed)

If you already run UE4SS on this game, installed without this installer, you can skip the installer. The loader is a regular UE4SS Lua mod. If you used the installer, keep updating with it instead: it does not take over files it did not write. The game folder path must be plain ASCII (no accents or letters like `ñ`): UE4SS cannot open files under other paths, and the installer checks this for you.

1. Close the game.
2. Download `AFModLoader-<version>.zip` from [Releases](https://github.com/danipr25/af-modloader/releases) (from 0.1.4 on) and extract it into `<game>\AlchemyFactory\Binaries\Win64\ue4ss\Mods`, so you get `ue4ss\Mods\AFModLoader\enabled.txt`. The empty `enabled.txt` makes UE4SS start it; there is nothing to add to `mods.txt`.
3. Create the folder `ue4ss\Mods\.data` (an empty folder named `.data` next to `AFModLoader`). The loader cannot create folders: without it the log says `the folder ... does not exist` and mods that save data cannot write.
4. Put mods in `ue4ss\Mods`, one folder per mod, next to `AFModLoader`.

The loader is tested with the UE4SS build the installer pins (`UE4SS_v3.0.1-1181-g83330635`, experimental). It was checked in game on 2026-10-24 with that build extracted by hand, sample mods included. Other builds may work but are not tested. To uninstall, delete `ue4ss\Mods\AFModLoader`; `ue4ss\Mods` also holds your mods and `.data`, so keep or delete those as you like. The installer does not take over a UE4SS it did not install: it stops and says so.

The installer needs no administrator rights and writes nothing to the registry (it only reads it, to find Steam and to follow the Windows light/dark setting). It stops if another UE4SS is already installed. It is not code-signed yet, so Windows SmartScreen may warn about it. Every file it touches is listed in [docs/installer.md](docs/installer.md).

## Development

Tools (on the PATH):

- Lua 5.4: `winget install --id DEVCOM.Lua`
- StyLua 2.5.2: `winget install --id JohnnyMorganz.StyLua --version 2.5.2`
- Luacheck 1.2.0: `luacheck.exe` from the [v1.2.0 release](https://github.com/lunarmodules/luacheck/releases/tag/v1.2.0), placed next to `lua.exe`
- .NET SDK 10, for the installer

Commands, from the repository root:

| Command | What it does |
|---|---|
| `lua scripts/check.lua` | Formatting, lint, Lua tests, and the installer's build, tests and format check. `--fix` applies the formatting. |
| `lua scripts/build-installer.lua` | Builds `dist/AFModLoader-Installer-<version>.exe`. |
| `lua scripts/dev-install.lua` | Copies the loader into a game that already has UE4SS (install it once with the installer). `--with-samples` also copies the sample mods. The game must be closed. `--help` for details. |

The game folder defaults to the Steam one. Pass another as the first argument or set `AF_GAME_DIR`.

Docs: [mod format](docs/mod-format.md) (how to write a mod), [installer](docs/installer.md), [UE4SS on this game](docs/ue4ss.md).

### Releasing

Work reaches `development` by pull request, and CI (the `check` job, the same as `lua scripts/check.lua`) must pass. Only the owner publishes, and only from GitHub Actions: nothing is built or uploaded from a personal machine.

1. On `development`, set the new version (`LOADER_VERSION` in `loader/AFModLoader/Scripts/main.lua`) and write its section in [CHANGELOG.md](CHANGELOG.md).
2. Open a pull request from `development` into `main` and merge it. `main` accepts nothing else.
3. Tag the merge commit `vX.Y.Z` (the version) on `main` and push the tag. The [release workflow](.github/workflows/release.yml) checks that the commit is on `main` and that the tag matches the code, runs the checks, builds the installer exe and the loader zip, attests them and publishes a GitHub release with the CHANGELOG section as notes.

To rehearse, run the Release workflow by hand from `main` ("Run workflow"): it does everything except the attestation and the release, and keeps the files and notes as a workflow artifact.

## License

MIT. See [LICENSE](LICENSE). Third-party code shipped with the loader is listed in [loader/AFModLoader/THIRD_PARTY.md](loader/AFModLoader/THIRD_PARTY.md).
