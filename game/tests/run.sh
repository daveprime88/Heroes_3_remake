#!/bin/zsh
# Runs the headless test suite. Fails on a test failure or on any script error,
# because a parse error can leave Godot running without a failing exit code.
cd "${0:A:h}/.." || exit 1
GODOT="${GODOT:-$HOME/.local/share/three-lanterns-toolchain/Godot.app/Contents/MacOS/Godot}"
LOG="$(mktemp -t lantern-tests)"
"$GODOT" --headless --path . --quit-after 2 --script res://tests/run_tests.gd >"$LOG" 2>&1
CODE=$?
cat "$LOG"
if grep -q -E "SCRIPT ERROR|Parse Error|Compile Error" "$LOG"; then
  echo "Script errors found in the test log."
  exit 1
fi
exit $CODE
