# Shared paths for the Android build scripts. Source this file, do not run it.
#
# Every tool and secret lives outside the repository. Override a path by
# setting the variable before you run a script. The defaults match the layout
# that tools/android-setup.sh creates on this Mac.

TL_TOOLCHAIN="${THREE_LANTERNS_TOOLCHAIN:-$HOME/.local/share/three-lanterns-toolchain}"
TL_GODOT="${THREE_LANTERNS_GODOT:-$TL_TOOLCHAIN/Godot.app/Contents/MacOS/Godot}"
TL_GODOT_VERSION="4.7.2.stable"
TL_BUILD_TOOLS_VERSION="36.1.0"

# The editor runs in self-contained mode because Godot.app/Contents/MacOS/._sc_
# exists. It then keeps its settings and export templates in editor_data next
# to Godot.app, not in ~/Library and not inside the app bundle.
TL_EDITOR_DATA="$(dirname "$(dirname "$(dirname "$(dirname "$TL_GODOT")")")")/editor_data"

# Godot reads JAVA_HOME and ANDROID_HOME as the defaults of its editor settings
# export/android/java_sdk_path and export/android/android_sdk_path, and saves
# them into editor_data on the first run.
export JAVA_HOME="${THREE_LANTERNS_JAVA_HOME:-$TL_TOOLCHAIN/jdk-extract/jdk-17.0.21.1+2/Contents/Home}"
export ANDROID_HOME="${THREE_LANTERNS_ANDROID_HOME:-$TL_TOOLCHAIN/android-sdk}"
TL_BUILD_TOOLS="$ANDROID_HOME/build-tools/$TL_BUILD_TOOLS_VERSION"

TL_SIGNING_DIR="${THREE_LANTERNS_SIGNING_DIR:-$HOME/.local/share/three-lanterns-signing}"
TL_KEYSTORE="$TL_SIGNING_DIR/release.keystore"
TL_KEYSTORE_PASS_FILE="$TL_SIGNING_DIR/release.pass"
TL_KEY_ALIAS="three-lanterns"
