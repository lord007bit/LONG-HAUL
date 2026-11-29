#!/usr/bin/env bash
# SANDBOX-ONLY workaround. The headless CI/sandbox image has libX11 but not
# libXrender/Xfixes/Xi/Xt/SM/ICE/xkbcommon/GL, which bpy links against even
# though background (no-UI) glTF export never calls them. This builds tiny
# stand-in libraries with the right SONAMEs whose functions abort loudly if
# ever called, so a real dependency can never be silently masked.
# On a normal workstation with Blender 5.3 installed, do NOT use this.
#   tools/blender/build_x11_stubs.sh /tmp/bpybuild/x11stubs
set -euo pipefail
OUT="${1:-/tmp/bpybuild/x11stubs}"
mkdir -p "$OUT"; cd "$OUT"
gen() { # gen <soname> <functions...>
	local so="$1"; shift
	{ echo '#include <stdio.h>'; echo '#include <stdlib.h>'
	  echo 'static void die(const char* n){fprintf(stderr,"x11stub: %s called (sandbox stub; real library required)\n",n);abort();}'
	  for f in "$@"; do echo "void $f(void){die(\"$f\");}"; done; } > "${so%%.so*}.c"
	gcc -shared -fPIC -O1 -Wl,-soname,"$so" -o "$so" "${so%%.so*}.c" $EXTRA_SRC
	EXTRA_SRC=""
}
EXTRA_SRC=""
gen libXi.so.6 XCloseDevice XFreeDeviceList XFreeDeviceState XGetExtensionVersion XListInputDevices XOpenDevice XQueryDeviceState XSelectExtensionEvent _XiGetDevicePresenceNotifyEvent
gen libXfixes.so.3 XFixesHideCursor XFixesShowCursor
echo 'void* XtStrings[64]; void* applicationShellWidgetClass; void* topLevelShellWidgetClass;' > xt_data.c
EXTRA_SRC="xt_data.c"
gen libXt.so.6 XtCreatePopupShell XtDestroyWidget XtDisplay XtOpenApplication XtRealizeWidget XtUnrealizeWidget XtWindow
gen libGL.so.1 glFinish glXChooseFBConfig glXCreateContext glXCreateNewContext glXCreateWindow glXDestroyContext glXGetCurrentContext glXGetCurrentDisplay glXGetCurrentDrawable glXGetProcAddress glXGetProcAddressARB glXGetVisualFromFBConfig glXMakeContextCurrent glXMakeCurrent glXQueryContext glXSwapBuffers
gen libxkbcommon.so.0 xkb_compose_state_feed xkb_compose_state_get_status xkb_compose_state_get_utf8 xkb_compose_state_new xkb_compose_state_reset xkb_compose_state_unref xkb_compose_table_new_from_locale xkb_compose_table_unref xkb_context_new xkb_context_unref xkb_keymap_key_get_syms_by_level xkb_keymap_key_repeats xkb_keymap_max_keycode xkb_keymap_min_keycode xkb_keymap_mod_get_index xkb_keymap_new_from_string xkb_keymap_num_layouts xkb_keymap_unref xkb_state_get_keymap xkb_state_key_get_one_sym xkb_state_key_get_utf8 xkb_state_new xkb_state_serialize_mods xkb_state_unref xkb_state_update_mask
gen libXrender.so.1 XRenderStubUnused
gen libSM.so.6 SmStubUnused
gen libICE.so.6 IceStubUnused
echo "X11_STUBS=$OUT"
