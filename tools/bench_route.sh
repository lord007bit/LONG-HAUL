#!/usr/bin/env bash
# Stage 7 S7-F performance gate: drives the Pune -> Solapur benchmark route
# in the real game (windowed, vsync off) and prints the BENCH_ROUTE report.
#
#   GODOT=... tools/bench_route.sh [low|medium|high|ultra] [extra game args]
#
# Run it on the Minimum machine with `low` or `medium` (target 30 fps average,
# 1 % low >= 24) and on the Recommended machine with `high` (60 fps, 1 % low
# >= 45). Exported builds take the same arguments after `--`:
#   LONG-HAUL.x86_64 -- --bench-route --bench-tier=high
# The JSON report is written to user://bench/ and copied to .test-out/.
# HEADLESS=1 runs a short smoke without a window (numbers are meaningless).
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-$(command -v godot || echo /tmp/gdbuild/godot-4.7.2-stable/bin/godot.linuxbsd.editor.x86_64)}"
TIER="${1:-high}"
shift || true
mkdir -p "$ROOT/.test-out"
LOG="$ROOT/.test-out/bench_route.log"
GODOT_ARGS=(--path "$ROOT/game" --disable-vsync --resolution 1920x1080)
USER_ARGS=(--bench-route "--bench-tier=$TIER")
if [ -n "${HEADLESS:-}" ]; then
  GODOT_ARGS=(--headless --path "$ROOT/game")
  USER_ARGS+=(--bench-max-s="${BENCH_MAX_S:-30}")
fi
"$GODOT" "${GODOT_ARGS[@]}" -- "${USER_ARGS[@]}" "$@" 2>&1 | tee "$LOG" | grep -E "BENCH_ROUTE|SCRIPT ERROR|ERROR:"
status=${PIPESTATUS[0]}
report="$(sed -n 's/^BENCH_ROUTE report=//p' "$LOG" | tail -1)"
if [ -n "$report" ] && [ -f "$report" ]; then
  cp "$report" "$ROOT/.test-out/bench_route.json"
  cat "$ROOT/.test-out/bench_route.json"
fi
exit "$status"
