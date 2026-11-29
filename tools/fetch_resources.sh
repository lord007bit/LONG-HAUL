#!/usr/bin/env bash
# Fetches the pinned reference repositories into .github-resources/ (git-ignored;
# see docs/production/cloned-repos.md) and verifies that every vendored copy in
# the repo is byte-identical to its pinned upstream.
#
#   tools/fetch_resources.sh            # fetch (sparse, shallow) + verify
#   tools/fetch_resources.sh --verify   # verify only (requires a previous fetch)
#
# Only repositories with a concrete Stage 1 use are listed (no clone padding).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RES="$ROOT/.github-resources"
mkdir -p "$RES"

# name | url | pinned commit | sparse paths ("" = whole tree)
REPOS=(
  "godot|https://github.com/godotengine/godot.git|ed1daf0bf001b61586d9930840f2f1394092c079|doc/classes modules/jolt_physics modules/gltf editor/import core/string core/config scene/3d/physics servers/physics_3d drivers/sdl main"
  "Gut|https://github.com/bitwes/Gut.git|aeb5d4f3f7f0a6c9b5e178876d6c99b791fda605|addons/gut"
  "awesome-gamedev-agent-skills|https://github.com/gamedev-skills/awesome-gamedev-agent-skills.git|c6ca6c41c839b68319ffc08430b99ab768debc32|"
)

fetch() { # name url sha paths
  local dir="$RES/$1"
  if [ -d "$dir/.git" ] && [ "$(git -C "$dir" rev-parse HEAD 2>/dev/null)" = "$3" ]; then
    echo "ok   $1 already at $3"; return; fi
  rm -rf "$dir"; mkdir -p "$dir"
  git -C "$dir" init -q
  git -C "$dir" remote add origin "$2"
  if [ -n "$4" ]; then
    git -C "$dir" sparse-checkout init --cone -q 2>/dev/null || git -C "$dir" sparse-checkout init --cone
    # shellcheck disable=SC2086
    git -C "$dir" sparse-checkout set $4
  fi
  git -C "$dir" fetch -q --depth 1 --filter=blob:none origin "$3"
  git -C "$dir" checkout -q FETCH_HEAD
  [ "$(git -C "$dir" rev-parse HEAD)" = "$3" ] || { echo "!! $1: HEAD is not the pinned commit"; exit 1; }
  echo "ok   $1 fetched at $3"
}

if [ "${1:-}" != "--verify" ]; then
  for r in "${REPOS[@]}"; do IFS='|' read -r n u s p <<<"$r"; fetch "$n" "$u" "$s" "$p"; done
fi

fail=0
# Vendored GUT must equal upstream addons/gut (Godot's generated *.uid files are ours).
if diff -rq -x '*.uid' "$RES/Gut/addons/gut" "$ROOT/game/addons/gut" >/tmp/gut.diff; then
  echo "ok   game/addons/gut == bitwes/Gut@aeb5d4f addons/gut"
else echo "!! vendored GUT differs from the pin:"; cat /tmp/gut.diff; fail=1; fi
# Vendored skills subset: every file we ship must equal upstream.
while IFS= read -r -d '' f; do
  rel="${f#"$ROOT/.skills/awesome-gamedev-agent-skills/"}"
  cmp -s "$f" "$RES/awesome-gamedev-agent-skills/$rel" || { echo "!! skills file differs or is not upstream: $rel"; fail=1; }
done < <(find "$ROOT/.skills/awesome-gamedev-agent-skills" -type f -print0)
[ $fail -eq 0 ] && echo "ok   .skills/awesome-gamedev-agent-skills is an unmodified subset of @c6ca6c4"
exit $fail
