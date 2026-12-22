#!/bin/bash
# Add the Mac and Windows export templates to the pinned Godot toolchain.
#
# Usage:
#   tools/desktop-setup.sh
#
# Run tools/android-setup.sh first. It installs Godot 4.7.2 and downloads the
# export templates archive, but it unpacks only the Android templates.
#
# This script copies only the missing desktop templates (see desktop-env.sh)
# into editor_data/export_templates/4.7.2.stable. It takes them from the
# templates archive after it checks the pinned SHA-512 digest. If no archive
# is on disk, it downloads the archive (about 1.3 GB) first. It never replaces
# a template that is already installed. A template with the wrong digest
# stops the script.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=tools/desktop-env.sh
source "$here/desktop-env.sh"

case "${1:-}" in
"") ;;
-h | --help) sed -n '2,15p' "$0"; exit 0 ;;
*) echo "Unknown argument: $1" >&2; exit 2 ;;
esac

fail() { echo "FAIL: $*" >&2; exit 1; }

[[ -x "$TL_GODOT" ]] || fail "Godot not found at $TL_GODOT. Run tools/android-setup.sh first."
[[ "$("$TL_GODOT" --version)" == "$TL_GODOT_VERSION"* ]] ||
	fail "Godot at $TL_GODOT is not $TL_GODOT_VERSION"
[[ -f "$TL_TOOLCHAIN/Godot.app/Contents/MacOS/._sc_" ]] ||
	fail "Godot is not in self-contained mode, so it would not read $TL_EDITOR_DATA. Run tools/android-setup.sh."

sha256() { shasum -a 256 "$1" | cut -d' ' -f1; }

missing=()
for entry in "${TL_DESKTOP_TEMPLATES[@]}"; do
	read -r name digest <<<"$entry"
	file="$TL_TEMPLATES/$name"
	if [[ -f "$file" ]]; then
		[[ "$(sha256 "$file")" == "$digest" ]] ||
			fail "$file does not match the pinned digest. Remove it by hand, then run this script again."
		echo "Present: $name"
	else
		missing+=("$name")
	fi
done
if [[ ${#missing[@]} -eq 0 ]]; then
	echo "Desktop templates ready in $TL_TEMPLATES"
	exit 0
fi

# tools/android-setup.sh keeps the archive in downloads/. An earlier manual
# setup on the first Mac left it at the top of the toolchain folder.
tpz=""
for candidate in "$TL_TOOLCHAIN/downloads/$(basename "$TL_TEMPLATES_URL")" "$TL_TOOLCHAIN/templates.tpz"; do
	if [[ -f "$candidate" ]]; then
		tpz="$candidate"
		break
	fi
done
if [[ -z "$tpz" ]]; then
	tpz="$TL_TOOLCHAIN/downloads/$(basename "$TL_TEMPLATES_URL")"
	mkdir -p "$(dirname "$tpz")"
	echo "Downloading $TL_TEMPLATES_URL"
	curl -fL --retry 3 -o "$tpz.part" "$TL_TEMPLATES_URL"
	mv "$tpz.part" "$tpz"
fi
echo "Checking $tpz"
[[ "$(shasum -a 512 "$tpz" | cut -d' ' -f1)" == "$TL_TEMPLATES_SHA512" ]] ||
	fail "Digest mismatch for $tpz. Delete it and run again."

# Unpack into a private folder first, then move each file into place only
# after its own digest matches.
unpack="$(mktemp -d "${TMPDIR:-/tmp}/three-lanterns-templates.XXXXXX")"
trap 'rm -rf "$unpack"' EXIT
mkdir -p "$TL_TEMPLATES"
for name in "${missing[@]}"; do
	unzip -q -j -o "$tpz" "templates/$name" -d "$unpack"
	for entry in "${TL_DESKTOP_TEMPLATES[@]}"; do
		read -r n digest <<<"$entry"
		[[ "$n" == "$name" ]] || continue
		[[ "$(sha256 "$unpack/$name")" == "$digest" ]] ||
			fail "$name in $tpz does not match the pinned digest"
	done
	mv "$unpack/$name" "$TL_TEMPLATES/$name"
	echo "Installed: $name"
done
[[ -f "$TL_TEMPLATES/version.txt" ]] || unzip -q -j -o "$tpz" templates/version.txt -d "$TL_TEMPLATES"
echo "Desktop templates ready in $TL_TEMPLATES"
