#!/bin/bash
# Build, sign and verify the Android APK of The Three Lanterns.
#
# Usage:
#   tools/android-build.sh [--ref GIT_REF | --project DIR] [--out APK]
#
#   --ref GIT_REF  Build game/ exactly as committed at GIT_REF. Use this for
#                  any APK that goes to a phone, so the APK maps to a commit.
#   --project DIR  Build a Godot project folder as it is on disk. Defaults to
#                  game/ in this checkout, with uncommitted changes.
#   --out APK      Signed APK path. Defaults to
#                  build/android/three-lanterns-<versionCode>.apk.
#
# The script needs the toolchain from tools/android-setup.sh and the key from
# tools/android-keystore.sh create. See tools/android-README.md.
#
# - Godot exports from a temporary copy of the project. An export imports
#   every asset and writes .godot/ in the project folder, and the shared
#   checkout must not change while another developer edits it.
# - The preset exports unsigned (package/signed=false), and apksigner signs
#   afterwards. Godot would pass the release password to apksigner as a
#   command-line argument that other processes can read. Here apksigner reads
#   the password from a 0600 file.
# - Godot already aligns the APK, with native libraries on 16 KB pages.
#   apksigner keeps that alignment, and android_verify.py checks it.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "$here/.." && pwd)"
# shellcheck source=tools/android-env.sh
source "$here/android-env.sh"

ref=""
project=""
out=""
while [[ $# -gt 0 ]]; do
	case "$1" in
	--ref) ref="$2"; shift 2 ;;
	--project) project="$2"; shift 2 ;;
	--out) out="$2"; shift 2 ;;
	-h | --help) sed -n '2,15p' "$0"; exit 0 ;;
	*) echo "Unknown argument: $1" >&2; exit 2 ;;
	esac
done
if [[ -n "$ref" && -n "$project" ]]; then
	echo "Give --ref or --project, not both." >&2
	exit 2
fi

fail() { echo "FAIL: $*" >&2; exit 1; }

# Check every prerequisite before the slow export starts.
[[ -x "$TL_GODOT" ]] || fail "Godot not found at $TL_GODOT"
"$TL_GODOT" --version | grep -q "^$TL_GODOT_VERSION" ||
	fail "Godot at $TL_GODOT is not $TL_GODOT_VERSION"
[[ -x "$JAVA_HOME/bin/java" ]] || fail "JDK not found at JAVA_HOME=$JAVA_HOME"
[[ -x "$TL_BUILD_TOOLS/apksigner" ]] || fail "apksigner not found in $TL_BUILD_TOOLS"
[[ -f "$TL_KEYSTORE" && -f "$TL_KEYSTORE_PASS_FILE" ]] ||
	fail "Release key not found in $TL_SIGNING_DIR. Restore the backup, or run tools/android-keystore.sh create for a new project only."

[[ -f "$TL_EDITOR_DATA/export_templates/$TL_GODOT_VERSION/android_release.apk" ]] ||
	fail "Android export template not found in $TL_EDITOR_DATA/export_templates/$TL_GODOT_VERSION. Run tools/android-setup.sh."

# A value saved in the editor settings overrides JAVA_HOME and ANDROID_HOME.
editor_settings="$TL_EDITOR_DATA/editor_settings-4.7.tres"
if [[ -f "$editor_settings" ]]; then
	for key in java_sdk_path android_sdk_path; do
		saved="$(sed -n "s|^export/android/$key = \"\(.*\)\"$|\1|p" "$editor_settings")"
		want="$JAVA_HOME"
		[[ "$key" == android_sdk_path ]] && want="$ANDROID_HOME"
		if [[ -n "$saved" && "$saved" != "$want" ]]; then
			fail "Editor setting export/android/$key is $saved, expected $want. Clear it in $editor_settings."
		fi
	done
fi

stage="$(mktemp -d "${TMPDIR:-/tmp}/three-lanterns-android.XXXXXX")"
trap 'rm -rf "$stage"' EXIT

if [[ -n "$ref" ]]; then
	commit="$(git -C "$repo" rev-parse --verify "$ref^{commit}")"
	git -C "$repo" archive --format=tar "$commit" game | tar -x -C "$stage"
	source_note="commit $commit"
else
	project="${project:-$repo/game}"
	[[ -f "$project/project.godot" ]] || fail "No project.godot in $project"
	mkdir -p "$stage/game"
	rsync -a --exclude '.godot/' "$project/" "$stage/game/"
	source_note="working tree $project"
	if git -C "$project" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
		head="$(git -C "$project" rev-parse HEAD)"
		dirty="$(git -C "$project" status --porcelain -- . | wc -l | tr -d ' ')"
		source_note="$source_note at $head with $dirty uncommitted paths"
	fi
fi
proj="$stage/game"
preset="$proj/export_presets.cfg"
[[ -f "$preset" ]] || fail "No export_presets.cfg in the project"

preset_value() {
	sed -n "s|^$1=\"\{0,1\}\([^\"]*\)\"\{0,1\}$|\1|p" "$preset" | head -1
}
package="$(preset_value 'package\/unique_name')"
version_code="$(preset_value 'version\/code')"
[[ "$(preset_value 'package\/signed')" == "false" ]] ||
	fail "Set package/signed=false in export_presets.cfg. This script signs the APK."
[[ -n "$package" && -n "$version_code" ]] || fail "Cannot read package or version code from the preset"

out="${out:-$repo/build/android/three-lanterns-$version_code.apk}"
[[ "$out" == *.apk ]] || fail "The output path must end in .apk so the log and build record have distinct names."
mkdir -p "$(dirname "$out")"
out="$(cd "$(dirname "$out")" && pwd)/$(basename "$out")"
log="${out%.apk}.log"
unsigned="$stage/unsigned.apk"

# Godot signs only when a keystore is configured. Clear any inherited one.
unset GODOT_ANDROID_KEYSTORE_RELEASE_PATH GODOT_ANDROID_KEYSTORE_RELEASE_USER \
	GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD

echo "Building $package versionCode $version_code from $source_note"
{
	echo "== import"
	"$TL_GODOT" --headless --path "$proj" --import
	echo "== export"
	"$TL_GODOT" --headless --path "$proj" --export-release "Android" "$unsigned"
} >"$log" 2>&1 || fail "Godot import or export failed. See $log"
# A script can fail to compile even when Godot exits successfully and writes an APK.
if grep -Eq 'SCRIPT ERROR|Parse Error|Compile Error|^ERROR:' "$log"; then
	fail "Godot reported errors before signing. See $log"
fi
[[ -s "$unsigned" ]] || fail "Godot reported success but wrote no APK. See $log"

signed="$stage/signed.apk"
"$TL_BUILD_TOOLS/apksigner" sign \
	--ks "$TL_KEYSTORE" --ks-key-alias "$TL_KEY_ALIAS" \
	--ks-pass "file:$TL_KEYSTORE_PASS_FILE" \
	--out "$signed" "$unsigned"

/usr/bin/python3 -I "$here/android_verify.py" "$signed" \
	--build-tools "$TL_BUILD_TOOLS" \
	--package "$package" --version-code "$version_code" \
	--cert-sha256-file "$here/android-signing-cert.sha256"

# Keep the last working APK until its replacement passes the release checks.
mv "$signed" "$out"
sha="$(shasum -a 256 "$out" | cut -d' ' -f1)"
cat >"${out%.apk}.txt" <<EOF
apk: $(basename "$out")
sha256: $sha
package: $package
versionCode: $version_code
source: $source_note
godot: $TL_GODOT_VERSION
built: $(date -u +%Y-%m-%dT%H:%M:%SZ)
EOF
echo "Signed APK: $out"
echo "SHA-256: $sha"
