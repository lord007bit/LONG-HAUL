#!/usr/bin/env bash
# Runs the Stage 1 vehicle physics spike benchmark headless with a fixed
# timestep; prints the JSON report. GODOT=... tools/bench.sh
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-$(command -v godot || echo /tmp/gdbuild/godot-4.7.2-stable/bin/godot.linuxbsd.editor.x86_64)}"
mkdir -p "$ROOT/.test-out"
export BENCH_OUT="$ROOT/.test-out/vehicle_bench.json"
"$GODOT" --headless --path "$ROOT/game" --fixed-fps 120 -s res://Tests/Bench/vehicle_bench.gd 2>&1 | tee "$ROOT/.test-out/bench.log" | grep -E "BENCH|VERDICT|ERROR"
cat "$BENCH_OUT"
