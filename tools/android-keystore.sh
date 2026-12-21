#!/bin/bash
# Create, or describe, the release signing key for The Three Lanterns.
#
# Usage:
#   tools/android-keystore.sh create        # once per project, never again
#   tools/android-keystore.sh fingerprint   # print the public certificate SHA-256
#
# The keystore and its password file live outside the repository, in
# $THREE_LANTERNS_SIGNING_DIR (default ~/.local/share/three-lanterns-signing).
# Android accepts an update only when it is signed with the same key as the
# installed app, so back up both files and never run "create" a second time.
#
# The password goes from a 0600 file straight to keytool with -storepass:file,
# so it never appears on a command line, in the environment or in the output.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=tools/android-env.sh
source "$here/android-env.sh"

keytool="$JAVA_HOME/bin/keytool"
command="${1:-}"

case "$command" in
create)
	if [[ -e "$TL_KEYSTORE" || -e "$TL_KEYSTORE_PASS_FILE" ]]; then
		echo "Refusing to overwrite the existing signing key in $TL_SIGNING_DIR." >&2
		echo "A new key cannot update an installed copy of the game." >&2
		exit 1
	fi
	mkdir -p "$TL_SIGNING_DIR"
	chmod 700 "$TL_SIGNING_DIR"
	umask 077
	# 32 random bytes, base64 without padding: printable and shell-safe.
	openssl rand -base64 32 | tr -d '=\n' >"$TL_KEYSTORE_PASS_FILE"
	chmod 600 "$TL_KEYSTORE_PASS_FILE"
	# A PKCS12 store uses one password for the store and the key.
	"$keytool" -genkeypair -noprompt \
		-keystore "$TL_KEYSTORE" -storetype PKCS12 \
		-storepass:file "$TL_KEYSTORE_PASS_FILE" \
		-alias "$TL_KEY_ALIAS" -keyalg RSA -keysize 4096 -sigalg SHA256withRSA \
		-validity 10000 -dname "CN=The Three Lanterns"
	chmod 600 "$TL_KEYSTORE"
	echo "Created $TL_KEYSTORE"
	echo "Back up $TL_SIGNING_DIR now. Losing it blocks future updates."
	"$0" fingerprint
	;;
fingerprint)
	"$keytool" -list -v -keystore "$TL_KEYSTORE" -storetype PKCS12 \
		-storepass:file "$TL_KEYSTORE_PASS_FILE" -alias "$TL_KEY_ALIAS" |
		awk -F': ' '/SHA256:/ { gsub(":", "", $2); print tolower($2); exit }'
	;;
*)
	echo "Usage: $0 create|fingerprint" >&2
	exit 2
	;;
esac
