# Shared paths for the desktop build scripts. Source this file, do not run it.
#
# The desktop builds reuse the toolchain that tools/android-setup.sh installs.
# This file repeats the few paths they need instead of sourcing
# tools/android-env.sh, so a change to the Android scripts cannot break them.
# Override a path by setting the variable before you run a script.

TL_TOOLCHAIN="${THREE_LANTERNS_TOOLCHAIN:-$HOME/.local/share/three-lanterns-toolchain}"
TL_GODOT="${THREE_LANTERNS_GODOT:-$TL_TOOLCHAIN/Godot.app/Contents/MacOS/Godot}"
TL_GODOT_VERSION="4.7.2.stable"

# The editor runs in self-contained mode because Godot.app/Contents/MacOS/._sc_
# exists. On macOS it then keeps its settings and export templates in
# editor_data next to Godot.app, not in ~/Library. A copy of editor_data inside
# Godot.app/Contents/MacOS is not used.
TL_EDITOR_DATA="$(dirname "$(dirname "$(dirname "$(dirname "$TL_GODOT")")")")/editor_data"
TL_TEMPLATES="$TL_EDITOR_DATA/export_templates/$TL_GODOT_VERSION"

# The official 4.7.2 export templates archive, the same pin as
# tools/android-setup.sh. Update the URL and the digest together.
TL_TEMPLATES_URL="https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz"
TL_TEMPLATES_SHA512="ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079"

# The desktop templates inside that archive, with their SHA-256 digests. The
# build checks these digests, so a template from another Godot build cannot
# slip into a release. macos.zip holds the universal (arm64 and x86_64) app.
TL_DESKTOP_TEMPLATES=(
	"macos.zip 88df5e2e6fee99088699be66e6d42e4da4fb0c5619d054297d755a49558a4792"
	"windows_release_x86_64.exe d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562"
)
