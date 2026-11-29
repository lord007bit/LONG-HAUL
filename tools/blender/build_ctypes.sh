#!/usr/bin/env bash
# SANDBOX-ONLY: the image has the libffi runtime (libffi.so.8) but no headers,
# so the from-source CPython 3.13 lacks _ctypes (needed by Blender's glTF
# exporter). Builds just the _ctypes extension against libffi 3.4.6 headers
# (GitHub tag) and the system libffi.so.8.
#   tools/blender/build_ctypes.sh /tmp/bpybuild
set -euo pipefail
DIR="${1:-/tmp/bpybuild}"; cd "$DIR"
PY="$DIR/py313/bin/python3.13"
"$PY" -c "import ctypes" 2>/dev/null && { echo "ctypes already available"; exit 0; }
[ -d libffi-src ] || { curl -sSL -o libffi.tgz https://codeload.github.com/libffi/libffi/tar.gz/refs/tags/v3.4.6; mkdir -p libffi-src; tar xzf libffi.tgz -C libffi-src --strip-components=1; }
mkdir -p ffi-inc ffi-lib
sed -e 's/@VERSION@/3.4.6/; s/@TARGET@/X86_64/; s/@HAVE_LONG_DOUBLE@/1/; s/@HAVE_LONG_DOUBLE_VARIANT@/0/; s/@FFI_EXEC_TRAMPOLINE_TABLE@/0/' libffi-src/include/ffi.h.in > ffi-inc/ffi.h
cp libffi-src/src/x86/ffitarget.h ffi-inc/
ln -sf /lib/x86_64-linux-gnu/libffi.so.8 ffi-lib/libffi.so
SRC=cpython-src/Modules/_ctypes
gcc -shared -fPIC -O2 -DPy_BUILD_CORE_MODULE -DHAVE_FFI_PREP_CIF_VAR=1 -DHAVE_FFI_PREP_CLOSURE_LOC=1 -DHAVE_FFI_CLOSURE_ALLOC=1 \
	-I"$DIR/py313/include/python3.13" -Icpython-src/Include/internal -Icpython-src/Include -Icpython-src -Iffi-inc -I$SRC \
	$SRC/_ctypes.c $SRC/callbacks.c $SRC/callproc.c $SRC/cfield.c $SRC/malloc_closure.c $SRC/stgdict.c \
	-Lffi-lib -l:libffi.so -o "$DIR/py313/lib/python3.13/lib-dynload/_ctypes.cpython-313-x86_64-linux-gnu.so"
"$PY" -c "import ctypes; print('ctypes ok')"
