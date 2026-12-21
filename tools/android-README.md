# Build The Three Lanterns for Android

Run `tools/android-build.sh --ref HEAD` from the repository root on the development Mac. This creates a signed APK for arm64 phones in landscape. The script uses a temporary copy of the committed game and checks the signature, permissions, SDK levels, native libraries and launch activity.

## Prepare another Apple silicon Mac

1. Read the [Android SDK terms](https://developer.android.com/studio/terms).
2. After you accept the terms, install Godot, its export templates, the JDK and the Android SDK.

   ```sh
   tools/android-setup.sh --accept-android-sdk-license
   ```

3. Restore the existing signing folder to `~/.local/share/three-lanterns-signing`.
4. Check the signing certificate.

   ```sh
   tools/android-keystore.sh fingerprint
   cat tools/android-signing-cert.sha256
   ```

The two digests must match. If they differ, restore the original key. Android rejects updates signed with a different key.

Keep a secure backup of both `release.keystore` and `release.pass` outside Git. Keep the folder at mode 0700 and both files at 0600. The `create` command is for a new project with its own certificate.

The installer uses `~/.local/share/three-lanterns-toolchain`. It installs Godot 4.7.2, Temurin 17, build tools 36.1.0 and the Android 36 platform. The Android CLI also keeps files in `~/.android`. The installer passes `--no-metrics`. See [android-env.sh](android-env.sh) for path overrides.

## Build a release

1. For each new release, increase `version/code` in [the preset](../game/export_presets.cfg).
2. Commit the game changes and preset together.
3. Build that commit.

   ```sh
   tools/android-build.sh --ref HEAD
   ```

4. Check for `All 14 checks passed.` and the APK path.

The script writes the APK, a text record and a Godot log in `build/android/`. The text record includes the Git commit and APK SHA-256 digest. The editor exports an unsigned APK. The script signs it separately so the password stays out of the command line.

For a local test with uncommitted changes, run `tools/android-build.sh --project game --out build/android/test.apk`. That build record gives the base commit and counts changed paths.

## Verify a copy

Set `version` to the version code in the build record. Use the certificate digest from the repository.

```sh
/usr/bin/python3 -I tools/android_verify_test.py
source tools/android-env.sh
version=1
/usr/bin/python3 -I tools/android_verify.py "build/android/three-lanterns-$version.apk" \
  --build-tools "$TL_BUILD_TOOLS" --package com.threelanterns.game \
  --version-code "$version" --cert-sha256-file tools/android-signing-cert.sha256
```

The verifier checks for a single pinned signer, v2 or v3 signing, 16 KB alignment and only arm64-v8a code. The APK must match the package, version code and target SDK. It must request no permissions and disable debugging. The checks also cover the minimum SDK and landscape launcher. They cannot tell whether the game draws a frame.

## Test a device

1. List attached devices.
2. Set `device` to the serial of the test device.
3. Install and start the verified APK.

```sh
source tools/android-env.sh
adb="$ANDROID_HOME/platform-tools/adb"
"$adb" devices
device=emulator-5580
version=1
"$adb" -s "$device" install -r "build/android/three-lanterns-$version.apk"
"$adb" -s "$device" shell am start -W -n com.threelanterns.game/com.godot.game.GodotAppLauncher
```

The `-r` option preserves the save when you install an update. Uninstalling the app deletes its local save.

4. Confirm that the harbour painting appears and that both hero buttons work.
5. Play offline and close the app during a battle.
6. Continue the battle and check that the previous attack resolved once.

## Troubleshooting

- **Black screen after launch.** Check the actual frame. The Android 36 emulator reported a successful start with Vulkan but failed to present a frame. The project uses the OpenGL ES compatibility renderer.
- **Wrong JDK or SDK.** Godot can save its first settings in `editor_data/editor_settings-4.7.tres`. The script reports any saved path that conflicts with the environment.
- **Missing templates.** Godot runs in self-contained mode. Its `editor_data/export_templates/4.7.2.stable/` directory sits next to `Godot.app`.
- **Manifest warnings.** The Godot template can produce warnings about a themed icon and a shared provider authority. Check the package on a device. Both installer and launcher worked on the Android 36 emulator.
