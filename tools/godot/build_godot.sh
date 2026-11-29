#!/usr/bin/env bash
# Reproducible build of the pinned Godot engine (LONG HAUL, ADR-002).
#
# Why: GitHub release binaries are unreachable from the development sandbox
# (research log T1), but codeload source tarballs are. This script builds a
# headless-capable Linux editor binary from the exact pinned tag.
#
# Usage: tools/godot/build_godot.sh [--with-display]
#   Default output: $GODOT_BUILD_DIR/godot-4.7.2-stable/bin/godot.linuxbsd.editor.x86_64
#   --with-display builds with X11/Wayland (needs system dev headers); the
#   default sandbox build is headless-only (no display drivers available).
#
# Environment:
#   GODOT_BUILD_DIR  work directory (default /tmp/gdbuild; not inside the repo)
#   JOBS             parallel compile jobs (default: nproc)
set -euo pipefail

GODOT_TAG="4.7.2-stable"
GODOT_COMMIT="ed1daf0bf001b61586d9930840f2f1394092c079"   # verified via GitHub API (research log R31)
SCONS_VERSION="4.11.1"

BUILD_DIR="${GODOT_BUILD_DIR:-/tmp/gdbuild}"
JOBS="${JOBS:-$(nproc)}"
DISPLAY_FLAGS="x11=no wayland=no"
if [[ "${1:-}" == "--with-display" ]]; then DISPLAY_FLAGS=""; fi

mkdir -p "$BUILD_DIR"
cd "$BUILD_DIR"

if [[ ! -x venv/bin/scons ]]; then
	python3 -m venv venv
	venv/bin/pip install --quiet "scons==${SCONS_VERSION}" pkgconf
fi

SRC="godot-${GODOT_TAG}"
if [[ ! -d "$SRC" ]]; then
	curl -fsSL -o godot-src.tar.gz "https://codeload.github.com/godotengine/godot/tar.gz/refs/tags/${GODOT_TAG}"
	tar xzf godot-src.tar.gz
fi

# Verify that the tag still points at the pinned commit (protects against a moved tag).
if command -v gh >/dev/null 2>&1; then
	actual="$(gh api "repos/godotengine/godot/commits/${GODOT_TAG}" --jq .sha 2>/dev/null || true)"
	if [[ -n "$actual" && "$actual" != "$GODOT_COMMIT" ]]; then
		echo "ERROR: tag ${GODOT_TAG} resolves to ${actual}, expected ${GODOT_COMMIT}" >&2
		exit 2
	fi
fi

cd "$SRC"
# shellcheck disable=SC2086
PATH="$BUILD_DIR/venv/bin:$PATH" nice scons platform=linuxbsd target=editor \
	$DISPLAY_FLAGS accesskit=no scu_build=yes scu_limit=48 linker=gold debug_symbols=no -j"$JOBS"

BIN="$BUILD_DIR/$SRC/bin/godot.linuxbsd.editor.x86_64"
"$BIN" --headless --version
echo "GODOT_BIN=$BIN"
