#!/usr/bin/env bash
# Import the audio in a throwaway Godot project, check playback, and copy the
# generated .import files back next to the audio.
#
# Godot must not import inside the shared checkout, because an import there
# writes game/.godot/ and can rewrite other assets' .import files. This
# script copies only game/assets/audio/ into a temporary project at the same
# res://assets/audio/ path, so the copied .import files are valid in the game.
#
# Usage: tools/score/godot/import_and_check.sh [path/to/Godot]
# Set PY to use another Python than the toolchain's.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "$here/../../.." && pwd)"
audio="$repo/game/assets/audio"
godot="${1:-$HOME/.local/share/three-lanterns-toolchain/Godot.app/Contents/MacOS/Godot}"
py="${PY:-$HOME/.local/share/three-lanterns-toolchain/audio/env/bin/python}"
# "name seconds" per music file. An ending loops from bar 7, not from 0 s.
offsets="$(cd "$here/.." && "$py" -B render.py --loop-offsets)"
work="$(mktemp -d "${TMPDIR:-/tmp}/lantern-audio-import.XXXXXX")"
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/assets/audio"
cp "$audio"/*.ogg "$audio"/*.wav "$work/assets/audio/"
cp "$here/check_playback.gd" "$work/"
cat > "$work/project.godot" <<'EOF'
config_version=5

[application]

config/name="Lantern audio import"
config/features=PackedStringArray("4.7", "Mobile")
EOF

# Seed each .import file with the settings that differ from Godot's
# defaults: music loops from its loop start, and effects never loop. Godot
# fills in the rest.
for f in "$work"/assets/audio/*.ogg; do
  name="$(basename "$f" .ogg)"
  offset="$(awk -v n="$name" '$1 == n { print $2 }' <<<"$offsets")"
  if [ -z "$offset" ]; then
    echo "render.py --loop-offsets does not list $name" >&2
    exit 1
  fi
  cat > "$f.import" <<EOF
[remap]

importer="oggvorbisstr"
type="AudioStreamOggVorbis"

[params]

loop=true
loop_offset=$offset
EOF
done
for f in "$work"/assets/audio/*.wav; do
  cat > "$f.import" <<'EOF'
[remap]

importer="wav"
type="AudioStreamWAV"

[params]

edit/loop_mode=1
EOF
done

"$godot" --headless --path "$work" --import 2>&1 | grep -v "^$" | tail -n 5
"$godot" --headless --path "$work" --script res://check_playback.gd

cp "$work"/assets/audio/*.import "$audio/"
echo "Copied $(ls "$work"/assets/audio/*.import | wc -l | tr -d ' ') .import files to $audio"
