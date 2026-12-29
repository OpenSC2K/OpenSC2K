# Installing original game assets on iPadOS

OpenSC2K does not include SimCity 2000 assets. You must supply your own copy of
the game. This guide describes the tested iPad prototype workflow: prepare the
media packs on a Mac, then copy them into the iPad app's shared `Documents`
folder.

## What the iPad app reads

The app reads packs from its writable `Documents` folder. In the iPad Files app
this folder appears as **OpenSC2K** under **On My iPad**. The same folder shows
as `/var/mobile/Containers/Data/Application/<uuid>/Documents/` inside the
game's own file picker — that is normal for an iOS sandbox.

Expected layout:

```text
Documents/
  packs/
    graphics/pack.json   palette.png, scenario-palette.png, large/, small/, medium/, ui/
    sound/pack.json      numbered .wav files
    music/pack.json      numbered .mid files
    data/pack.json       DATA/, CITIES/, SCENARIO/, SCURKART/
  FluidR3Mono_GM.sf3     General MIDI SoundFont for music
  cities/                saved .sc2 / .sc2x cities
```

Each `pack.json` is mandatory. The game ignores a pack kind whose manifest is
missing, but it disables the city tools when there is no valid graphics pack.

## Step 1: prepare the packs on the Mac

Use your own original game files. The repository never modifies them.

### Option A — in-game importer

Run OpenSC2K on the Mac, choose **Import Assets**, and select your installed
game folder, `.app`, extracted files, or a mounted disc image. The importer
writes four packs into the Mac app's data folder (`~/Library/Application
Support/Godot/app_userdata/OpenSC2K/packs/<import-name>`).

### Option B — command-line exporter

From the repository root, with Godot 4.7:

```sh
godot --headless --audio-driver Dummy --path game \
  --script tools/export_original_packs.gd -- /path/to/SIMCITY2000 ext
```

This writes `ext/graphics`, `ext/sound`, `ext/music`, and `ext/data` from the
source folder without changing the source. The `ext/` folder is git-ignored
because it holds copyrighted original media.

## Step 2: assemble the folder to copy

`tools/bundle_packs_for_ipad.py` copies the four packs into
`game/bundled_packs/`, which is also git-ignored:

```sh
python3 tools/bundle_packs_for_ipad.py ext
# or, for packs made by the Mac game:
python3 tools/bundle_packs_for_ipad.py \
  "$HOME/Library/Application Support/Godot/app_userdata/OpenSC2K/packs/<import-name>"
```

The resulting `game/bundled_packs/` directory can be copied to the iPad as
`Documents/packs`. You can also skip the script and copy the four pack folders
directly into a folder named `packs` on the iPad, as long as each one contains
its `pack.json`.

## Step 3: copy the packs to the iPad

**Preferred — iPad Files app:**
Connect the iPad, open **Files → On My iPad → OpenSC2K**, and copy the `packs`
folder there. Nested subfolders and large files work normally.

**Scripted — USB and devicectl:**

```sh
tools/install_packs_on_ipad.sh [device-udid] /path/to/packs
```

This copies the packs and the SoundFont into the app data container. It
requires full Xcode and a paired, connected iPad.

**Finder caveat:** macOS Finder's iOS **Files** tab is unreliable for this app;
it may not descend into the app's subfolders. Use the iPad Files app or the
script instead.

## Step 4: add the SoundFont

iPadOS has no system General MIDI sound set, so music needs a bundled SoundFont:

```sh
python3 tools/download_ipad_soundfont.py
```

The script downloads the MIT-licensed `FluidR3Mono_GM.sf3` and checks its
SHA-256. Copy the file into `Documents/` so the path is:

```text
Documents/FluidR3Mono_GM.sf3
```

`tools/install_packs_on_ipad.sh` does this automatically when the file is in
`game/bundled_packs/soundfont/`.

## Step 5: launch and verify

Force-quit OpenSC2K on the iPad and launch it again. Packs are read at startup,
so a relaunch is required after any change.

- If the city, SCURK, scenario, and new-city buttons are active, the graphics
  and data packs loaded.
- If the WAV tool sounds play, the sound pack loaded.
- If the title music plays, FluidSynth found both its embedded framework and
  the SoundFont.

If the main menu shows **Import Assets**, the graphics pack was not found.
Check that `Documents/packs/graphics/pack.json` exists and that the `packs`
folder is not nested one level too deep (for example
`Documents/packs/packs/graphics`).

## Syncing cities between Mac and iPad

The main menu has a **Sync Cities** button. On the iPad it uses the folder you
choose with **Choose iCloud Sync Folder** (the system document picker); on the
Mac it uses `~/Library/Mobile Documents/com~apple~CloudDocs/OpenSC2K/cities`.
Choose the same iCloud Drive folder on both devices.

The sync keeps a JSON index in the shared folder with the hash of each city at
the last successful sync. A city changed on only one device is copied to the
other. If both changed, the local copy wins and the other is kept in the shared
folder with a `.conflict-<timestamp>` suffix. This needs no paid Apple
Developer account: the document picker grants access to a user-selected iCloud
Drive folder.

Manual copying also works. Cities are ordinary `.sc2` and `.sc2x` files. Copy
them in either direction:

- **Mac:** `~/Library/Application Support/Godot/app_userdata/OpenSC2K/cities`
  (or `data/cities` for a portable install).
- **iPad:** **Files → On My iPad → OpenSC2K → cities**.

After copying, force-quit and relaunch the app on the receiving device. Do not
edit the same city on both devices at once: there is no merge, and the last
copied file wins. Recent autosaves live in the OS temporary folder and are not
synced.

The iCloud app-container capability needs a paid Apple Developer Program team;
the prototype is signed with a personal team, so it cannot use that capability.
The document-picker folder above needs no entitlement and works with a personal
team. Sync is manual: run **Sync Cities** on the iPad before and after a session.
The game itself always reads and saves the local `cities` folder (that is also
where **Open City** starts), so a city changed on the iPad is only in iCloud
after a sync.

## Notes for the PR

- No original game files or SoundFont binaries are committed. Both `ext/` and
  `game/bundled_packs/` are git-ignored.
- The iPad export preset sets `UIFileSharingEnabled` and
  `LSSupportsOpeningDocumentsInPlace`, which is what makes the app visible in
  the iPad Files app and Finder's file-sharing view.
- The in-game asset `FileDialog` uses `ACCESS_FILESYSTEM` and is not usable on
  iPadOS. This manual Files-app copy is the prototype's asset import path. A
  `UIDocumentPicker` bridge exists for choosing the iCloud sync folder, but not
  yet for importing packs.
- See [docs/ipad-port.md](ipad-port.md) for the build, export, and device
  installation steps.
