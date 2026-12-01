#!/usr/bin/env bash
# Stage 7 S7-C: regenerate the golden saves v1..v5 from the code of the
# commit that introduced each save version (docs/stage-7 plan, Key results).
# Each old tree is exported with `git archive`, imported once, and runs
# tools/save/make_golden.gd. Output: game/Tests/Fixtures/Saves/save_vN.*
#   GODOT=<godot 4.7.2 binary> tools/save/make_golden_saves.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
GODOT="${GODOT:?set GODOT to the Godot 4.7.2 binary}"
OUT="$ROOT/game/Tests/Fixtures/Saves"
WORK="${WORK:-/tmp/golden_saves}"
mkdir -p "$OUT" "$WORK"
declare -A COMMITS=([1]=08992e2 [2]=52ec2c9 [3]=3e14464 [4]=2a53fee [5]=d7eb86e)
for v in 1 2 3 4 5; do
  c="${COMMITS[$v]}"
  dir="$WORK/v$v"
  rm -rf "$dir" && mkdir -p "$dir"
  git -C "$ROOT" archive "$c" game | tar -x -C "$dir"
  "$GODOT" --headless --path "$dir/game" --import >"$dir/import.log" 2>&1 || true
  "$GODOT" --headless --path "$dir/game" --import >>"$dir/import.log" 2>&1 || true
  "$GODOT" --headless --path "$dir/game" -s "$ROOT/tools/save/make_golden.gd" -- "$OUT/save_v$v.lhsave.json" 2>&1 | grep -E "make_golden|ERROR|SCRIPT" || true
  test -s "$OUT/save_v$v.lhsave.json" || { echo "v$v: no save written (see $dir/import.log)"; exit 1; }
done
ls -la "$OUT"
