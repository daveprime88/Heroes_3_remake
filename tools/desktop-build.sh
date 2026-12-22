#!/bin/bash
# Build, check and package the Mac and Windows releases of The Three Lanterns.
#
# Usage:
#   tools/desktop-build.sh [--ref GIT_REF | --project DIR] [--out DIR]
#                          [--platform mac|windows|all] [--version X.Y.Z]
#
#   --ref GIT_REF  Build game/ exactly as committed at GIT_REF. Use this for
#                  any archive that goes to the family, so it maps to a commit.
#   --project DIR  Build a Godot project folder as it is on disk. Defaults to
#                  game/ in this checkout, with uncommitted changes.
#   --out DIR      Folder for the archives, the log and the build record.
#                  Defaults to build/desktop in this checkout.
#   --platform     Build only one platform. Defaults to all.
#   --version      Version for the archive names and the app metadata.
#                  Defaults to application/config/version in project.godot,
#                  then to version/name in the Android preset.
#
# Run tools/android-setup.sh and then tools/desktop-setup.sh once on a new Mac.
# See tools/desktop-README.md.
#
# - Godot exports from a temporary copy of the project, as in
#   tools/android-build.sh. An export imports every asset and writes .godot/,
#   and the shared checkout must not change while another developer edits it.
# - In that copy, tools/desktop-presets.cfg replaces export_presets.cfg. The
#   checkout's file holds only the Android preset and belongs to the Android
#   build, so this script never adds to it or depends on its preset numbers.
# - The scripts in tools/ always come from this checkout, also with --ref.
# - Each archive is checked before it replaces an older archive in --out:
#   tools/desktop_verify.py reads both archives, codesign checks the unpacked
#   Mac app, and the Mac app starts headless once for each CPU architecture.
#   Nothing checks the Windows build by running it.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "$here/.." && pwd)"
# shellcheck source=tools/desktop-env.sh
source "$here/desktop-env.sh"

ref=""
project=""
out=""
platform="all"
version=""
while [[ $# -gt 0 ]]; do
	case "$1" in
	--ref) ref="$2"; shift 2 ;;
	--project) project="$2"; shift 2 ;;
	--out) out="$2"; shift 2 ;;
	--platform) platform="$2"; shift 2 ;;
	--version) version="$2"; shift 2 ;;
	-h | --help) sed -n '2,20p' "$0"; exit 0 ;;
	*) echo "Unknown argument: $1" >&2; exit 2 ;;
	esac
done
if [[ -n "$ref" && -n "$project" ]]; then
	echo "Give --ref or --project, not both." >&2
	exit 2
fi
case "$platform" in
mac) platforms=(mac) ;;
windows) platforms=(windows) ;;
all) platforms=(mac windows) ;;
*) echo "--platform must be mac, windows or all." >&2; exit 2 ;;
esac

fail() { echo "FAIL: $*" >&2; exit 1; }
sha256() { shasum -a 256 "$1" | cut -d' ' -f1; }
want() { [[ " ${platforms[*]} " == *" $1 "* ]]; }

# Check every prerequisite before the slow export starts.
[[ -x "$TL_GODOT" ]] || fail "Godot not found at $TL_GODOT. Run tools/android-setup.sh."
[[ "$("$TL_GODOT" --version)" == "$TL_GODOT_VERSION"* ]] ||
	fail "Godot at $TL_GODOT is not $TL_GODOT_VERSION"
for entry in "${TL_DESKTOP_TEMPLATES[@]}"; do
	read -r name digest <<<"$entry"
	[[ -f "$TL_TEMPLATES/$name" ]] || fail "Template $name not found in $TL_TEMPLATES. Run tools/desktop-setup.sh."
	[[ "$(sha256 "$TL_TEMPLATES/$name")" == "$digest" ]] ||
		fail "Template $TL_TEMPLATES/$name does not match the pinned digest in tools/desktop-env.sh."
done

stage="$(mktemp -d "${TMPDIR:-/tmp}/three-lanterns-desktop.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
# macOS sets TMPDIR with a trailing slash, so the path above holds "//". With
# a private HOME, the Godot editor then fails to create a user data folder.
# pwd -P also resolves /var to /private/var.
stage="$(cd "$stage" && pwd -P)"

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
[[ -f "$proj/project.godot" ]] || fail "No project.godot in game/ at $ref"

# ini_value FILE KEY: the first value of KEY, without quotes. grep -m 1 stops
# by itself: a pipe into head could end in SIGPIPE, which pipefail and set -e
# would turn into an exit.
ini_value() {
	local line
	[[ -f "$1" ]] || return 0
	line="$(grep -m 1 "^$2=" "$1" || true)"
	line="${line#*=}"
	line="${line#\"}"
	echo "${line%\"}"
}
if [[ -z "$version" ]]; then
	version="$(ini_value "$proj/project.godot" 'config/version')"
fi
if [[ -z "$version" ]]; then
	version="$(ini_value "$proj/export_presets.cfg" 'version/name')"
fi
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] ||
	fail "Version '$version' is not X.Y.Z. Pass --version."

out="${out:-$repo/build/desktop}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
log="$out/desktop-$version.log"
: >"$log"
echo "Building The Three Lanterns $version (${platforms[*]}) from $source_note"
echo "Log: $log"

# On macOS Godot puts user:// under $HOME/Library/Application Support/Godot.
# The game, a --script run and also the editor's --import and
# --export-release use it: the editor creates the project's user data folder,
# which is the same folder as the real game's save. So every Godot run here
# gets a private HOME in the stage, and no run can read or change a real
# save. Self-contained mode finds editor_data from the Godot path, not HOME.
private_home() {
	mkdir -p "$stage/home-$1"
	echo "$stage/home-$1"
}

# Godot colours its log even when the output is a file. Strip the colour codes
# so that a pattern anchored at the line start still matches.
strip_colour() { perl -pe 's/\e\[[0-9;]*m//g' "$1"; }
# A script can fail to compile even when Godot exits with status 0.
ERROR_PATTERN='SCRIPT ERROR|Parse Error|Compile Error|^ERROR:'
# check_log reads a file, not a pipe: grep -q in a pipe can stop the writer
# with SIGPIPE, and pipefail would then hide a match.
check_log() {
	local plain="$stage/plain.log" errors
	strip_colour "$1" >"$plain"
	errors="$(grep -E "$ERROR_PATTERN" "$plain" || true)"
	if [[ -n "$errors" ]]; then
		sed -n '1,5p' <<<"$errors" >&2
		fail "$2 reported errors. See $log"
	fi
}
# run STEP CMD...: run a command, append its output to the build log, and fail
# on a non-zero status or an error line.
run() {
	local step="$1" part="$stage/step.log"
	shift
	echo "== $step" >>"$log"
	if ! "$@" >"$part" 2>&1; then
		cat "$part" >>"$log"
		fail "$step failed. See $log"
	fi
	cat "$part" >>"$log"
	check_log "$part" "$step"
}

# The icon is the project icon (application/config/icon), rendered sharp.
icon_res="$(ini_value "$proj/project.godot" 'config/icon')"
icon_src="$proj/${icon_res#res://}"
[[ -f "$icon_src" ]] || fail "Project icon $icon_res not found"
icon="$stage/icon-1024.png"
if [[ "$icon_src" == *.svg ]]; then
	run "render icon" env HOME="$(private_home icon)" \
		"$TL_GODOT" --headless --script "$here/desktop_icon.gd" -- "$icon_src" "$icon" 1024
else
	cp "$icon_src" "$icon"
fi

sed -e "s|@ICON@|$icon|g" -e "s|@VERSION@|$version|g" "$here/desktop-presets.cfg" >"$proj/export_presets.cfg"

run "import" env HOME="$(private_home editor)" "$TL_GODOT" --headless --path "$proj" --import

archive_name() { echo "The Three Lanterns $version for $1.zip"; }
# instructions PLATFORM DEST: the player instructions with the version filled in.
instructions() {
	sed "s|@VERSION@|$version|g" "$here/desktop-how-to-play-$1.txt" >"$2"
}
# pack FOLDER ZIP: zip one folder. ditto keeps the Unix modes that the Mac app
# needs. The flags leave out resource forks, extended attributes and the
# quarantine flag, so the ZIP has no __MACOSX folder.
pack() { ditto -c -k --norsrc --noextattr --noqtn --keepParent "$1" "$2"; }

verify() {
	local plat="$1" template="$2"
	echo "== verify $plat archive" >>"$log"
	/usr/bin/python3 -I "$here/desktop_verify.py" "$plat" "$stage/$(archive_name "$3")" \
		--template "$template" --version "$version" | tee -a "$log" ||
		fail "The $plat archive failed its checks. See $log"
}

if want mac; then
	pkg="$stage/pkg-mac/The Three Lanterns"
	mkdir -p "$pkg"
	run "export macOS" env HOME="$(private_home editor)" "$TL_GODOT" --headless --path "$proj" --export-release macOS "$pkg/The Three Lanterns.app"
	instructions mac "$pkg/How to play.txt"
	pack "$pkg" "$stage/$(archive_name Mac)"
	verify mac "$TL_TEMPLATES/macos.zip" Mac
fi

if want windows; then
	pkg="$stage/pkg-windows/The Three Lanterns"
	mkdir -p "$pkg"
	run "export Windows" env HOME="$(private_home editor)" "$TL_GODOT" --headless --path "$proj" --export-release Windows "$pkg/The Three Lanterns.exe"
	# Notepad on Windows 10 before 1809 shows LF-only text as one line.
	instructions windows "$stage/readme.txt"
	perl -pe 's/\n/\r\n/' "$stage/readme.txt" >"$pkg/How to play.txt"
	pack "$pkg" "$stage/$(archive_name Windows)"
	verify windows "$TL_TEMPLATES/windows_release_x86_64.exe" Windows
fi

# smoke ARCH APP: start the unpacked Mac app headless with a
# private HOME, no audio device and a time limit, then check its output.
smoke() {
	local arch="$1" app="$2" home part="$stage/smoke-$1.log"
	home="$(private_home "smoke-$arch")"
	echo "== smoke test $arch" >>"$log"
	# env -i keeps the user's environment out of the run, and HOME decides
	# where Godot writes user data on macOS.
	env -i HOME="$home" PATH=/usr/bin:/bin TMPDIR="$stage/" \
		arch "-$arch" "$app/Contents/MacOS/The Three Lanterns" \
		--headless --audio-driver Dummy -- --check-startup >"$part" 2>&1 &
	local pid=$! waited=0 status
	while kill -0 "$pid" 2>/dev/null; do
		if ((waited >= 120)); then
			kill "$pid" 2>/dev/null || true
			cat "$part" >>"$log"
			fail "Smoke test $arch did not finish in 120 seconds. See $log"
		fi
		sleep 1
		waited=$((waited + 1))
	done
	status=0
	wait "$pid" || status=$?
	cat "$part" >>"$log"
	((status == 0)) || fail "Smoke test $arch exited with status $status. See $log"
	check_log "$part" "Smoke test $arch"
	grep -Fq 'The Three Lanterns title screen is ready.' "$part" ||
		fail "The title screen did not open on $arch. See $log"
	if grep -q 'leaked at exit' "$part"; then
		fail "The app did not release its resources on $arch. See $log"
	fi
	[[ -d "$home/Library/Application Support/Godot/app_userdata/The Three Lanterns" ]] ||
		fail "Smoke test $arch wrote no user data folder under the private HOME. See $log"
	echo "PASS  smoke test $arch: exit 0, no errors, user data in the private HOME" | tee -a "$log"
}

if want mac; then
	# Test the archive as the family receives it, not the export folder.
	unpacked="$stage/unpacked-mac"
	ditto -x -k "$stage/$(archive_name Mac)" "$unpacked"
	app="$unpacked/The Three Lanterns/The Three Lanterns.app"
	echo "== codesign" >>"$log"
	codesign --verify --deep --strict --verbose=2 "$app" >>"$log" 2>&1 ||
		fail "The unpacked Mac app has no valid signature. See $log"
	# Read the output into a variable first. In a pipe, grep -q can exit
	# before codesign finishes, and pipefail then reports a failure.
	details="$(codesign -dv "$app" 2>&1)"
	echo "$details" >>"$log"
	grep -q '^Signature=adhoc$' <<<"$details" ||
		fail "The Mac app is not signed ad hoc. See $log"
	echo "PASS  Mac signature: valid ad hoc signature after unpacking" | tee -a "$log"
	smoke arm64 "$app"
	# The universal app also runs on Intel Macs. Rosetta can run that half
	# here. Without Rosetta, report the gap instead of installing it.
	if arch -x86_64 /usr/bin/true 2>/dev/null; then
		smoke x86_64 "$app"
	else
		echo "SKIP  smoke test x86_64: Rosetta is not installed" | tee -a "$log"
	fi
fi

# Every check passed. Replace older archives and write the build record.
record="$out/desktop-$version.txt"
{
	echo "version: $version"
	echo "source: $source_note"
	tools_dirty="$(git -C "$repo" status --porcelain -- tools 2>/dev/null | wc -l | tr -d ' ')"
	echo "tools: $repo/tools at $(git -C "$repo" rev-parse HEAD 2>/dev/null || echo unknown) with $tools_dirty uncommitted paths"
	echo "godot: $TL_GODOT_VERSION"
	echo "built: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} >"$record"
for plat in "${platforms[@]}"; do
	label="Mac"
	[[ "$plat" == windows ]] && label="Windows"
	name="$(archive_name "$label")"
	mv "$stage/$name" "$out/$name"
	echo "$label: $name sha256 $(sha256 "$out/$name")" >>"$record"
	echo "$label archive: $out/$name"
done
echo "Build record: $record"
