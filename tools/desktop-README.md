# Mac and Windows builds

`tools/desktop-build.sh` makes two ZIP files that the family can play offline:

- `The Three Lanterns <version> for Mac.zip` holds a universal app for Apple Silicon and Intel Macs, signed ad hoc.
- `The Three Lanterns <version> for Windows.zip` holds one 64-bit `.exe` with the game data inside, not signed.

Each ZIP holds one folder, `The Three Lanterns`, with the game and `How to play.txt`. The instructions come from `tools/desktop-how-to-play-mac.txt` and `tools/desktop-how-to-play-windows.txt`. They explain the controls, private build status and save location.

Android stays the main build. The desktop scripts reuse its pinned Godot toolchain but do not read or change the Android preset, the Android scripts or the signing key.

## Set up a new Mac

1. Run the Android setup, which installs Godot 4.7.2 and downloads the templates archive:

   ```sh
   tools/android-setup.sh --accept-android-sdk-license
   ```

2. Add the Mac and Windows templates:

   ```sh
   tools/desktop-setup.sh
   ```

   The script checks the SHA-512 digest of the templates archive, and then the SHA-256 digest of each template. It copies only the missing templates into `editor_data/export_templates/4.7.2.stable` and never replaces one. If no archive is on disk, it downloads the archive (about 1.3 GB) first.

## Build

To try the current working tree, run:

```sh
tools/desktop-build.sh --out "$TMPDIR/desktop-test"
```

For an archive that goes to the family, build a commit:

```sh
tools/desktop-build.sh --ref HEAD
```

The archives, `desktop-<version>.log` and the build record `desktop-<version>.txt` go to `build/desktop/` unless you give `--out`. Git ignores `build/`. The build record lists the source commit and the SHA-256 digest of each archive. Use `--platform mac` or `--platform windows` to build one platform. The version comes from `application/config/version` in `game/project.godot`, then from `version/name` in the Android preset. Use `--version X.Y.Z` to set it by hand.

A Mac build and a Windows build take about one minute together on an Apple Silicon Mac.

## What the build checks

The script stops before it replaces an older archive in `--out` if one of these checks fails:

- Godot exits with status 0 and prints no script, parse, compile or `ERROR:` line.
- `tools/desktop_verify.py` reads each ZIP. It checks the file list, the CRCs, the Mac universal binary and its execute bit, the bundle identifier and version, the Windows PE header, the Windows version resource, the game icon, and the PCK. The PCK must hold the compiled scripts for Godot 4.7.2 and no file from `tests/`.
- `codesign` accepts the unpacked Mac app and reports an ad hoc signature.
- The unpacked Mac app starts with `--headless --audio-driver Dummy -- --check-startup`, once natively and once under Rosetta. The app checks the title screen and follows its normal close path. Errors, leaks and a missing startup message fail the build.

Every Godot run uses a private `HOME` in a temporary folder, so the build never reads or changes a real save in `~/Library/Application Support/Godot`.

To run the unit tests of the verifier:

```sh
/usr/bin/python3 -I tools/desktop_verify_test.py
```

## Known gaps

- Nobody has started the Windows build. The checks are static. Test it on a Windows PC before you give it to the family.
- The headless smoke test does not draw anything. The renderer, the window, the mouse input and the sound are untested on desktop.
- Apple has not notarised the Mac app. An app downloaded from another computer can trigger a security warning.
- Test mouse controls and window resizing separately from the headless checks.
