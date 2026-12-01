#!/usr/bin/env bash
# LONG HAUL headless test runner (testing-strategy §3). Exit non-zero on any
# failure, including script/parse errors that Godot itself does not turn
# into an exit code.
#   GODOT=/path/to/godot tools/test.sh [gut args...]
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GAME="$ROOT/game"
GODOT="${GODOT:-$(command -v godot || echo /tmp/gdbuild/godot-4.7.2-stable/bin/godot.linuxbsd.editor.x86_64)}"
OUT="${TEST_OUT:-$ROOT/.test-out}"
mkdir -p "$OUT"
fail=0
step() { printf '\n=== %s\n' "$*"; }
scan() { # fail on engine/script errors in a log
  if grep -nE 'SCRIPT ERROR|Parse Error|^ERROR:|Failed to load script|Compile Error' "$1" | grep -vE 'Condition "!FileAccess::exists|res://Tests/.*expected_error' ; then
    echo "!! errors found in $1"; return 1; fi; return 0; }
leaks() { # Stage 7: objects or resources still alive at exit
  if grep -nE 'ObjectDB instances were leaked|resources still in use at exit' "$1"; then
    echo "!! leaks at exit in $1"; return 1; fi; return 0; }
scan_scripts() { # GUT already fails tests on unexpected push_error/engine errors
  # (and lets tests assert expected ones), so only script failures matter here.
  if grep -nE 'SCRIPT ERROR|Parse Error|Failed to load script|Compile Error' "$1"; then
    echo "!! script errors found in $1"; return 1; fi; return 0; }

"$GODOT" --version || { echo "godot not found at $GODOT"; exit 2; }

step "lint: localization"
python3 "$ROOT/tools/loc/loc_lint.py" || fail=1
python3 "$ROOT/tools/loc/hardcoded_lint.py" || fail=1
python3 "$ROOT/tools/career/story_lint.py" || fail=1
step "lint: Hindi shaping (HarfBuzz through the game's font chain)"
HB_PY="${HB_PYTHON:-python3}"
if "$HB_PY" -c "import uharfbuzz" 2>/dev/null; then
  "$HB_PY" "$ROOT/tools/loc/hindi_shaping.py" || fail=1
  "$HB_PY" "$ROOT/tools/loc/hindi_shaping.py" --self-test >/dev/null || { echo "!! hindi_shaping self-test failed"; fail=1; }
elif [ -n "${CI:-}" ]; then
  echo "!! uharfbuzz missing in CI (pip install -r tools/loc/requirements.txt)"; fail=1
else
  echo "-- hindi_shaping skipped: uharfbuzz missing (pip install -r tools/loc/requirements.txt, or HB_PYTHON=.venv/bin/python)"
fi
step "lint: recorded voice lines (keys, languages, formats)"
python3 "$ROOT/tools/audio/voice_lines.py" check || fail=1
step "audit: licences, provenance and placeholders (Stage 7 S7-B)"
python3 "$ROOT/tools/audit/release_audit.py" --json "$OUT/release_audit.json" || fail=1
step "lint: boundaries + deprecated API"
python3 "$ROOT/tools/lint/boundary_lint.py" || fail=1
python3 "$ROOT/tools/lint/deprecated_api_lint.py" || fail=1
step "lint: UI hybrid pattern (layouts in .tscn, code only for dynamic content)"
python3 "$ROOT/tools/lint/ui_scene_lint.py" || fail=1
python3 "$ROOT/tools/lint/ui_scene_lint.py" --self-test || fail=1
step "lint: .skills/godot-4.7.2-api notes (verified content only)"
GODOT_SRC="${GODOT_SRC:-$( [ -d "$ROOT/.github-resources/godot/core" ] && echo "$ROOT/.github-resources/godot" || echo /tmp/gdbuild/godot-4.7.2-stable)}"
if [ -d "$GODOT_SRC/core" ]; then
  python3 "$ROOT/tools/godot/verify_api_notes.py" --src "$GODOT_SRC" || fail=1
else
  python3 "$ROOT/tools/godot/verify_api_notes.py" || fail=1
fi
python3 "$ROOT/tools/godot/test_verify_api_notes.py" >/dev/null || { echo "!! verify_api_notes negative tests failed"; fail=1; }
step "assets: validator + its negative tests"
python3 "$ROOT/tools/blender/validate_asset.py" --all "$GAME/Assets" --json "$OUT/assets.json" || fail=1
python3 "$ROOT/tools/blender/test_validate_asset.py" || fail=1

step "import"
# On a cold cache (fresh clone / CI) the editor loads project.godot, the theme
# and the translation list before their resources have been imported, and logs
# "Cannot open file ... .translation / .fontdata" errors. Pass 1 is scanned
# with ONLY those exact cold-cache signatures removed (a broken asset reports
# its error in this pass and is not re-reported later, so pass 1 must be
# scanned). Pass 2 runs warm and is scanned with no exceptions; anything the
# filter hid that is really broken (fonts, theme, translations load at every
# start) fails there.
COLD_START_RE="Cannot open file 'res://(Data/Localization/[A-Za-z]+\.(en|hi)\.translation|\.godot/imported/[^']+\.fontdata)'|Failed loading resource: res://(Data/Localization/[A-Za-z]+\.(en|hi)\.translation|\.godot/imported/[^ ]+\.fontdata|Assets/Fonts/[A-Za-z-]+\.ttf|UI/Theme/long_haul_theme\.tres)\.?\s*$|long_haul_theme\.tres:[0-9]+ - Parse Error: \[ext_resource\] referenced non-existent resource at: res://Assets/Fonts/|Error loading custom project theme 'res://UI/Theme/long_haul_theme\.tres'"
"$GODOT" --headless --path "$GAME" --import >"$OUT/import-bootstrap.log" 2>&1
grep -vE "$COLD_START_RE" "$OUT/import-bootstrap.log" >"$OUT/import-bootstrap.filtered.log"
scan "$OUT/import-bootstrap.filtered.log" || fail=1
"$GODOT" --headless --path "$GAME" --import >"$OUT/import.log" 2>&1
scan "$OUT/import.log" || fail=1

step "generate theme"
"$GODOT" --headless --path "$GAME" -s "$ROOT/tools/godot/gen_theme.gd" >"$OUT/theme.log" 2>&1 || fail=1
scan "$OUT/theme.log" || fail=1

step "compile every script (warnings as errors)"
"$GODOT" --headless --path "$GAME" -s "$ROOT/tools/godot/compile_all.gd" >"$OUT/compile.log" 2>&1 || { grep -E "compile_all|FAILED|SCRIPT ERROR" -A1 "$OUT/compile.log"; fail=1; }
grep -E "^compile_all" "$OUT/compile.log"

step "world: committed macro relief matches the deterministic compiler"
"$GODOT" --headless --path "$GAME" -s "$ROOT/tools/world/build_relief.gd" -- --check >"$OUT/relief.log" 2>&1 || { tail -n 5 "$OUT/relief.log"; fail=1; }
scan "$OUT/relief.log" || fail=1

step "GUT"
"$GODOT" --headless --path "$GAME" -s res://addons/gut/gut_cmdln.gd \
  -gdir=res://Tests -ginclude_subdirs -gprefix=test_ -gsuffix=.gd -gexit -glog=1 \
  -gjunit_xml_file="$OUT/junit.xml" "$@" >"$OUT/gut.log" 2>&1
gut_rc=$?
tail -n 40 "$OUT/gut.log"
[ $gut_rc -eq 0 ] || { echo "!! GUT exit $gut_rc"; fail=1; }
scan_scripts "$OUT/gut.log" || fail=1
leaks "$OUT/gut.log" || fail=1

step "vehicles: §9 envelope bench (all roster trucks, rollover, slosh, jackknife, fade, repeatability)"
"$GODOT" --headless --path "$GAME" --fixed-fps 120 -s res://Tests/Bench/envelope_bench.gd \
  >"$OUT/envelope.log" 2>&1
env_rc=$?
grep -E "^VERDICT|^envelope_bench:" "$OUT/envelope.log"
[ $env_rc -eq 0 ] || { echo "!! envelope bench exit $env_rc"; fail=1; }
scan_scripts "$OUT/envelope.log" || fail=1

step "smoke: main scene 300 frames"
"$GODOT" --headless --path "$GAME" --quit-after 300 >"$OUT/smoke.log" 2>&1
scan "$OUT/smoke.log" || fail=1
leaks "$OUT/smoke.log" || fail=1

step "release flow: new career, pause, save, exit, Continue, credits (the same check runs in exported builds)"
"$GODOT" --headless --path "$GAME" -- --release-smoke >"$OUT/release_smoke.log" 2>&1
rs_rc=$?
grep -E "^RELEASE_SMOKE" "$OUT/release_smoke.log"
{ [ $rs_rc -eq 0 ] && grep -q "^RELEASE_SMOKE OK" "$OUT/release_smoke.log"; } || { echo "!! release smoke exit $rs_rc"; fail=1; }
scan "$OUT/release_smoke.log" || fail=1
leaks "$OUT/release_smoke.log" || fail=1

echo; [ $fail -eq 0 ] && echo "ALL CHECKS PASSED" || echo "CHECKS FAILED"
exit $fail
