#!/usr/bin/env bash
# Builds a private CPython 3.13 (+ zlib) from GitHub source and installs the
# Blender 5.3 Python module (bpy) from PyPI into it, for headless asset export.
#
# Why: bpy 5.3.0 wheels are cp313-only and the sandbox ships Python 3.11 with no
# dev headers and no apt access (research log T3). Only github/codeload and PyPI
# are reachable, so everything is built from source.
#
# Usage: tools/blender/setup_bpy.sh      -> prints BPY_PYTHON=<path>
# Env:   BPY_BUILD_DIR (default /tmp/bpybuild), JOBS (default nproc)
set -euo pipefail

PY_TAG="v3.13.9"
ZLIB_TAG="v1.3.1"
BPY_VERSION="5.3.0"

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"   # before the cd below
DIR="${BPY_BUILD_DIR:-/tmp/bpybuild}"
JOBS="${JOBS:-$(nproc)}"
PREFIX="$DIR/py313"
mkdir -p "$DIR"
cd "$DIR"

if [[ ! -f "$PREFIX/lib/libz.a" ]]; then
	curl -fsSL -o zlib.tgz "https://codeload.github.com/madler/zlib/tar.gz/refs/tags/${ZLIB_TAG}"
	rm -rf zlib-src && mkdir zlib-src && tar xzf zlib.tgz -C zlib-src --strip-components=1
	(cd zlib-src && ./configure --prefix="$PREFIX" && make -j"$JOBS" && make install)
fi

if [[ ! -x "$PREFIX/bin/python3.13" ]]; then
	curl -fsSL -o cpython.tgz "https://codeload.github.com/python/cpython/tar.gz/refs/tags/${PY_TAG}"
	rm -rf cpython-src && mkdir cpython-src && tar xzf cpython.tgz -C cpython-src --strip-components=1
	cd cpython-src
	CPPFLAGS="-I$PREFIX/include" LDFLAGS="-L$PREFIX/lib -Wl,-rpath,$PREFIX/lib" \
		./configure --prefix="$PREFIX" --enable-shared --without-ensurepip
	make -j"$JOBS"
	make install
	cd "$DIR"
fi

PY="$PREFIX/bin/python3.13"
"$PY" -c "import zlib, sys; print('python', sys.version.split()[0], 'zlib', zlib.ZLIB_VERSION)"

# pip: the 3.13 interpreter has no ssl module (no OpenSSL headers), so wheels are
# downloaded by the system pip and installed offline.
mkdir -p wheels
# bpy 5.3 has runtime dependencies (cattrs, ...); resolve them for the cp313
# manylinux target (dependency resolution for a foreign target requires
# --only-binary=:all:).
python3 -m pip download --only-binary=:all: --python-version 3.13 --implementation cp --abi cp313 \
	--platform manylinux_2_28_x86_64 --platform manylinux_2_17_x86_64 --platform manylinux2014_x86_64 --platform any \
	"bpy==${BPY_VERSION}" numpy pip -d wheels
if ! "$PY" -c "import pip" >/dev/null 2>&1; then
	"$PY" "$(ls wheels/pip-*.whl)/pip" install --no-index --find-links wheels pip
fi
"$PY" -m pip install --no-index --find-links wheels "bpy==${BPY_VERSION}" numpy
"$HERE/build_ctypes.sh" "$DIR"
# Sandbox images without X11 client libraries: build abort-on-call stand-ins
# (see build_x11_stubs.sh). Not needed on a desktop with Blender's deps.
if ! "$PY" -c "import bpy" >/dev/null 2>&1; then
	"$HERE/build_x11_stubs.sh" "$DIR/x11stubs"
	export LD_LIBRARY_PATH="$DIR/x11stubs${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
	echo "X11_STUBS=$DIR/x11stubs (export LD_LIBRARY_PATH before running bpy)"
fi
"$PY" -c "import bpy; print('bpy', bpy.app.version_string)"
echo "BPY_PYTHON=$PY"
