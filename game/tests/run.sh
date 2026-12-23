#!/bin/zsh
# Start from an empty import cache to catch missing files before export.
# Each runner uses its own scene tree. A private HOME also protects the
# player's save and volume settings during tests that stop and resume a game.
set -eu
project="${0:A:h}/.."
GODOT="${GODOT:-$HOME/.local/share/three-lanterns-toolchain/Godot.app/Contents/MacOS/Godot}"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/lantern-tests.XXXXXXXX")"
# Resolve macOS temporary directory aliases before Godot derives user://.
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch/home" "$scratch/game"
rsync -a --exclude '.godot/' "$project/" "$scratch/game/"
cd "$scratch/game"
export HOME="$scratch/home"

# A Godot script error can leave the process running or return exit code zero.
# Require a complete result from every suite as well as a clean engine log.
run_engine() {
    local phase="$1" log="$scratch/$1.log"
    shift
    if ! "$GODOT" --headless --audio-driver Dummy --path . "$@" >"$log" 2>&1 ||
        grep -Eq 'SCRIPT ERROR|Parse Error|Compile Error|^ERROR:|leaked at exit' "$log"; then
        cat "$log"
        return 1
    fi
    if [[ "$phase" == import ]]; then
        return
    fi
    if ! grep -Eq '^[1-9][0-9]* passed, 0 failed$' "$log"; then
        cat "$log"
        return 1
    fi
    printf '%s  ' "$phase"
    grep ' passed, 0 failed$' "$log"
}

run_engine import --editor --import
# If loading a suite fails, its runner can stay in the scene tree without
# reaching quit(). The frame limit lets the log check report that failure.
# The adventure suite needed about 4,500 frames at 127 tests. Some tests wait
# on the clock, and a headless run draws many frames in that time, so the
# limit leaves a wide margin.
for suite in tests/run_tests.gd tests/run_*_tests.gd; do
    run_engine "${suite:t:r}" --quit-after 40000 --script "res://$suite"
done
