# iPadOS port

This document tracks the work to run OpenSC2K on an iPad. The port targets an
iPad Air with a Magic Keyboard and trackpad. Touch gestures and a touch-first
UI are deliberately deferred.

## Target and signing

- Device used for testing: iPad Air 11-inch (M3), iPadOS 27.2.
- Apple Developer Team ID: set your own in the `iPad` and `iOS Simulator`
  presets in `game/export_presets.cfg` (`application/app_store_team_id`); it is
  intentionally left empty in the repository. A free Personal Team in Xcode
  works for device installs; it cannot use the iCloud app-container capability
  (see city sync in `docs/ipad-assets.md`).
- Bundle identifier: `net.22b5.opensc2k` (same as the macOS app; bundle IDs are
  not shared across platforms in a conflicting way).
- The Mac has full Xcode installed. `xcode-select` still points at the Command
  Line Tools, so commands that need the iOS SDK use
  `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.
- The login keychain can re-lock; if Xcode codesigning fails with
  `errSecInternalComponent`, unlock the Mac and retry.

## Toolchain

Installed on this Mac for the port:

- Godot 4.7 stable (project requirement) and its export templates.
- Rust 1.100 with `aarch64-apple-ios` and `aarch64-apple-ios-sim` targets.
- Xcode 27.2 with the iOS 27.2 SDK.

From a fresh checkout, the setup is:

```sh
rustup target add aarch64-apple-ios aarch64-apple-ios-sim
python3 tools/build_native.py --ios
```

`--ios` builds the six Godot GDExtension crates (the five game modules plus
the `ios_input` pointer bridge). The standalone desktop binary (`native/app`,
X11/Wayland) is not part of the iOS build. Desktop builds also compile
`ios_input`, as an inert stub whose methods are no-ops: GDScript references
`IosInput` behind `OS.has_feature("ios")` guards, but the class name must
resolve at parse time, so desktop packages ship the stub library too.

## How the iOS build fits together

1. `tools/build_native.py --ios` cross-compiles the six bridge crates for
   `aarch64-apple-ios` and copies the dylibs into
   `game/bin/opensc2k_<module>/ios/`.
2. The `.gdextension` files list `ios.debug` and `ios.release` library paths.
3. The Godot iOS exporter turns dylibs into signed `.framework` bundles inside
   the generated Xcode project and codesigns them. No custom export template is
   needed for this step.
4. The `iPad` export preset in `game/export_presets.cfg` targets iPad only,
   forces landscape, and enables ETC2/ASTC textures. The renderer override in
   `game/project.godot` selects the Mobile renderer on iOS (Metal), while the
   simulator keeps the Compatibility renderer.

## Bundling the original game assets

See [docs/ipad-assets.md](ipad-assets.md) for the full user-facing steps to
prepare packs on a Mac and copy them to the iPad.

The iPad has no mounted game folder and the game's file dialogs use the
desktop filesystem, so the port carries imported packs inside the app:

```sh
# from the repository root; the source folder is the user's own game files
godot --headless --audio-driver Dummy --path game \
  --script tools/export_original_packs.gd -- /path/to/SIMCITY2000 ext
python3 tools/bundle_packs_for_ipad.py
```

`game/bundled_packs/` is git-ignored because it holds copyrighted original
media. The original files are never modified.

Copy the packs into the app container on the device after the first launch:

```sh
xcrun devicectl list devices   # find your iPad's UDID
tools/install_packs_on_ipad.sh <device-udid>
```

The game looks in `<user://>/packs`, which on iOS is `Documents/packs` inside
the app's data container. The `res://bundled_packs` fallback in
`MediaPack.default_folder()` is a secondary path; copying the packs into
`Documents/packs` is what makes them load reliably on the current iPadOS build.
The iPad preset still includes `bundled_packs/*` in the export.

Export an Xcode project:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  "$GODOT" --headless --path game --export-debug "iPad" ../local/releases/OpenSC2K-iPad
```

## Copying assets with Finder or the Files app

The iPad preset enables `UIFileSharingEnabled` and
`LSSupportsOpeningDocumentsInPlace`, so OpenSC2K appears under **Files → On My
iPad (or your Mac over USB) → OpenSC2K** and in Finder's device **Files** tab.
Copy these folders into the app's `Documents` directory:

```text
Documents/packs/graphics/pack.json   (+ sprite PNGs and palettes)
Documents/packs/sound/pack.json       (+ WAV files)
Documents/packs/music/pack.json       (+ MIDI files)
Documents/packs/data/pack.json        (+ DATA, CITIES, SCENARIO, SCURKART)
Documents/FluidR3Mono_GM.sf3          (music SoundFont)
```

`tools/bundle_packs_for_ipad.py` produces exactly that layout in
`game/bundled_packs/`, and `tools/install_packs_on_ipad.sh` copies it over USB
with `devicectl`. You can instead drag the same folders into the app's
`Documents` folder in Finder or the Files app. The game reads packs at startup,
so force-quit and relaunch OpenSC2K after changing them.

## MIDI music on iPad

The iOS build now includes FluidSynth and an MIT-licensed GM SoundFont:

```sh
python3 tools/build_native.py --ios          # also builds FluidSynth for iOS
python3 tools/download_ipad_soundfont.py     # FluidR3Mono_GM.sf3, SHA-256 checked
tools/install_packs_on_ipad.sh <device-udid> # copies packs and the SoundFont
```

`tools/build_fluidsynth.py` cross-compiles the pinned upstream sources with a
CMake iOS toolchain. The Godot exporter converts the resulting dylib into a
signed `.framework` beside the audio extension, and the runtime loader looks
for it there. `SoundFontCatalog.system_path()` uses the bundled FluidR3 Mono
file in the app's Documents folder, since iOS has no system GM sound set.

FluidSynth is LGPL-2.1-or-later. On desktop it is a replaceable dylib; on iOS
it is an embedded framework, so replacing it requires a rebuild followed by
re-signing. This matches how other iOS projects ship it: FluidSynth upstream
now publishes official iOS builds (`contrib/ios_build.sh` builds a dynamic
framework), wrappers such as `fluidsynth-kmp` ship it as an embedded
XCFramework, and App Store apps (for example the game Ginst and Tunebook for
iPad) link it with a pointer to the upstream source.

The FluidSynth licensing FAQ asks iOS distributors to release FluidSynth
changes under the LGPL and to release the rest of the app as source (or
linkable objects) so users can relink against a different FluidSynth; it also
notes the App Store mechanism itself is questionable under the LGPL, which
several copyright holders have said they will not actively complain about when
those conditions are met. OpenSC2K is fully open source, so the relink
condition is met by rebuilding from source, though the framework is still a
separate library rather than statically linked. This port is distributed by
sideloading (Xcode personal team), not the App Store. Review the difference
before any App Store release.

## Simulator path (no device registration needed)

The simulator uses the Compatibility renderer and its own dylibs:

```sh
python3 tools/build_native.py --ios --ios-simulator
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  godot --headless --audio-driver Dummy --path game \
  --export-debug "iOS Simulator" ../local/sim/OpenSC2K-iPadSimulator
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild -project ../local/sim/OpenSC2K-iPadSimulator.xcodeproj \
    -scheme OpenSC2K-iPadSimulator -configuration Debug \
    -destination 'generic/platform=iOS Simulator' \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
    -derivedDataPath ../local/sim/derived build
xcrun simctl list devices available   # find your simulator's UDID
xcrun simctl boot <simulator-udid>
xcrun simctl install booted ../local/sim/derived/Build/Products/Debug-iphonesimulator/OpenSC2K-iPadSimulator.app
xcrun simctl launch booted net.22b5.opensc2k.simulator
xcrun simctl io booted screenshot /tmp/opensc2k-sim.png
```

Keep the simulator export in a directory with no other iOS export beside it.
Godot's generated project searches `$(PROJECT_DIR)/**` for frameworks, so a
sibling device export would otherwise supply arm64-device dylibs to the
simulator link.

Then build, install, launch and inspect on the paired iPad:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild -project ../local/releases/OpenSC2K-iPad/OpenSC2K-iPad.xcodeproj \
    -scheme OpenSC2K-iPad -configuration Debug \
    -destination 'id=<device-udid>' build

xcrun devicectl list devices   # find your iPad's UDID
xcrun devicectl device install app --device <device-udid> <path-to-app>
xcrun devicectl device process launch --device <device-udid> net.22b5.opensc2k
xcrun devicectl device capture screenshot --device <device-udid> \
  --destination /tmp/opensc2k-ipad.png
```

## Status

Done:

- iOS export presets (`iPad`, `iOS Simulator`) and renderer override.
- iOS entries in all six `.gdextension` files, including `ios_input`.
- iOS device and simulator cross-builds of the native extensions. Device
  dylibs link the device compiler-rt for QuickJS; simulator dylibs keep debug
  symbols (`-C strip=none`) because Xcode 27 rejects the 4-byte-aligned
  LINKEDIT string pool from stripped simulator dylibs.
- A Python 3.11 compatibility fallback in `tools/build_fluidsynth.py` so the
  desktop FluidSynth build works with the system Python on this Mac.
- An `export_ipad.sh` helper that sets `DEVELOPER_DIR` and runs the export.
- An iOS fallback to bundled original-game packs, plus a script to copy them
  into the project before export.
- A native UIKit bridge (`native/ios_input`): trackpad hover position (used for
  the placement preview), two-finger scroll (converted to mouse-wheel events),
  the iCloud sync folder picker, and suspend-based Exit. On desktop the same
  crate builds as an inert stub.
- iPad-specific UI rules: no hidden custom mouse cursor.
- City sync with a user-selected iCloud Drive folder (document picker plus a
  JSON hash index); see `docs/ipad-assets.md`. Sync is manual via **Sync
  Cities**; **Open City** and saving use the local `cities` folder.
- Full-bleed artwork for every iPad icon size, so iOS applies the only corner
  mask and no black wedges show on the Home Screen.

Verified on device (iPad Air 11-inch M3, iPadOS 27.2, Magic Keyboard/trackpad;
assets imported from the owner's own Windows-edition game files):

- The signed Xcode project exports, installs and launches on the iPad Air.
- The main menu shows with live buttons and the original city background, and
  no Import Assets prompt once packs are in `Documents/packs`.
- City tools work, including the trackpad placement preview and two-finger
  scrolling of the map.
- Cities save and reopen; **Open City** starts in the local `cities` folder.
- WAV effects and MIDI title music play (embedded FluidSynth framework plus
  `Documents/FluidR3Mono_GM.sf3`).
- Exit runs the normal save flow, then suspends the app.
- Install over the existing app with `devicectl device install app` instead of
  uninstalling first; uninstalling clears the developer-trust record and makes
  iOS ask for approval again.

Not yet done (ordered by priority):

1. A proper iOS asset import flow. `FileDialog.ACCESS_FILESYSTEM` is
   desktop-only; packs are copied in with the Files app or
   `install_packs_on_ipad.sh`.
2. UI: fixed 1280x800 whole-pixel scaling, dense 32 px toolbar buttons, and
   safe-area insets need iPad-specific rules.
3. Input: touch gestures and a touch-first UI are deferred (the port
   targets Magic Keyboard/trackpad). The custom binding system accepts only
   `InputEventKey` and `InputEventMouse*` and will need a touch path later.
4. Mods, script storage, clipboard and "Open Mods Folder" assume desktop paths
   and a shell `open` command; review before a release build.

## Known constraints

- The iOS simulator only supports the Compatibility renderer, while the device
  build uses Metal. A separate simulator preset with a custom `simulator`
  feature tag and Compatibility renderer is a later step.
- The JavaScript runtime uses vendored QuickJS compiled with `cc`. The iOS
  build passes the iOS SDK to `cc` through target-specific `CC_*`/`CFLAGS_*`
  environment variables.
- The remote API and validation suites run on macOS; they are not available
  inside the iOS app. Use the iPad log and screenshots for device validation.
