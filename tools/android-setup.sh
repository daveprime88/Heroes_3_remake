#!/bin/bash
# Install the pinned Android export toolchain for The Three Lanterns.
#
# Usage:
#   tools/android-setup.sh --accept-android-sdk-license
#
# The flag records that the person who runs the script has read and accepted
# the Android SDK terms at https://developer.android.com/studio/terms. The
# Android CLI that installs the SDK packages shows those terms but does not
# ask for consent, so this script asks for it instead.
#
# The script is idempotent: it skips each part that is already present. Each
# download is checked against a digest pinned below before it is unpacked.
# Everything goes into $THREE_LANTERNS_TOOLCHAIN (see tools/android-env.sh).
#
# Side effect outside the toolchain folder: the Android CLI writes its own
# binary, a terms-shown marker and a metrics spool to ~/.android. The script
# passes --no-metrics, which the CLI documents as the way to turn off its
# usage metrics.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=tools/android-env.sh
source "$here/android-env.sh"

if [[ "${1:-}" != "--accept-android-sdk-license" ]]; then
	sed -n '2,10p' "$0"
	exit 2
fi

# Pinned downloads. Update a URL and its digest together.
GODOT_URL="https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_macos.universal.zip"
GODOT_SHA512="38aa16e5bba2083941fc5b3e54be0089bd4cc35e32415f5b9fd9a8a6a7b9818255d44532ea8ef94b5aef56c4b407c2d634fa4f657e4ebe681ebbf59b7bac69ca"
TEMPLATES_URL="https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz"
TEMPLATES_SHA512="ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079"
# Eclipse Temurin 17, from the Adoptium API and its .sha256.txt file.
JDK_URL="https://github.com/adoptium/temurin17-binaries/releases/download/jdk-17.0.21.1%2B2/OpenJDK17U-jdk_aarch64_mac_hotspot_17.0.21.1_2.tar.gz"
JDK_SHA256="2a88ccb044a8fb00957be93245da6357c11b55717511509d147cbcc5d93b2109"
# Android command-line tools 24.0, SHA-1 from
# https://dl.google.com/android/repository/repository2-3.xml (the only
# digest that Google publishes for this archive).
CMDLINE_URL="https://dl.google.com/android/repository/commandlinetools-mac_arm64-17093898_latest.zip"
CMDLINE_SHA1="5b48dd166df0f8c1fd468a2420f1b763df069a9c"
# Godot 4.7.2 targets API 36 and looks for apksigner in build-tools 36.x.
# The prebuilt-template export needs no NDK, CMake or Gradle.
SDK_PACKAGES=(platform-tools "build-tools/$TL_BUILD_TOOLS_VERSION" platforms/android-36 cmdline-tools/latest)

downloads="$TL_TOOLCHAIN/downloads"
mkdir -p "$downloads"

# fetch URL ALGORITHM DIGEST: download once into $downloads, then check it.
fetch() {
	local url="$1" algo="$2" digest="$3"
	local file="$downloads/$(basename "${url//%2B/+}")"
	[[ -f "$file" ]] || curl -fL --retry 3 -o "$file" "$url"
	if [[ "$(shasum -a "$algo" "$file" | cut -d' ' -f1)" != "$digest" ]]; then
		echo "Digest mismatch for $file. Delete it and run again." >&2
		exit 1
	fi
	echo "$file"
}

if [[ ! -x "$TL_GODOT" ]]; then
	zip="$(fetch "$GODOT_URL" 512 "$GODOT_SHA512")"
	unzip -q "$zip" -d "$TL_TOOLCHAIN"
	# Self-contained mode keeps editor settings and templates in editor_data
	# next to Godot.app, so the editor changes nothing in ~/Library.
	touch "$TL_TOOLCHAIN/Godot.app/Contents/MacOS/._sc_"
fi
"$TL_GODOT" --version | grep -q "^$TL_GODOT_VERSION"

templates="$TL_EDITOR_DATA/export_templates/$TL_GODOT_VERSION"
if [[ ! -f "$templates/android_release.apk" ]]; then
	tpz="$(fetch "$TEMPLATES_URL" 512 "$TEMPLATES_SHA512")"
	mkdir -p "$templates"
	unzip -q -j -o "$tpz" templates/android_release.apk templates/android_debug.apk \
		templates/version.txt -d "$templates"
fi

if [[ ! -x "$JAVA_HOME/bin/java" ]]; then
	tgz="$(fetch "$JDK_URL" 256 "$JDK_SHA256")"
	mkdir -p "$TL_TOOLCHAIN/jdk-extract"
	tar -xzf "$tgz" -C "$TL_TOOLCHAIN/jdk-extract"
fi
"$JAVA_HOME/bin/java" -version 2>&1 | head -1

android_cli="$ANDROID_HOME/cmdline-tools/latest/bin/android"
if [[ ! -x "$android_cli" ]]; then
	zip="$(fetch "$CMDLINE_URL" 1 "$CMDLINE_SHA1")"
	mkdir -p "$ANDROID_HOME/bootstrap"
	unzip -q -o "$zip" -d "$ANDROID_HOME/bootstrap"
	android_cli="$ANDROID_HOME/bootstrap/cmdline-tools/bin/android"
fi
# The Android CLI checks each package against the digest in Google's
# repository manifest before it unpacks the package.
"$android_cli" --no-metrics --sdk="$ANDROID_HOME" sdk install "${SDK_PACKAGES[@]}"
"$ANDROID_HOME/cmdline-tools/latest/bin/android" --no-metrics --sdk="$ANDROID_HOME" sdk list

[[ -x "$TL_BUILD_TOOLS/apksigner" ]]
echo "Toolchain ready in $TL_TOOLCHAIN"
