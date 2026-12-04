#!/usr/bin/env bash
# Build the host simulator with clang/gcc (macOS / Linux). Mirrors sim/build.bat.
# Run "pio run -e cyd" once first so .pio/libdeps (LovyanGFX, ArduinoJson) exists.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$HERE/.."
LIBD="$ROOT/.pio/libdeps/cyd"
LGFX="$LIBD/LovyanGFX/src"
OBJ="$HERE/obj"
CXX="${CXX:-c++}"
CC="${CC:-cc}"
JOBS="${JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)}"

if [ ! -d "$LGFX" ]; then
  echo "Missing $LGFX - run \"pio run -e cyd\" first." >&2
  exit 1
fi
mkdir -p "$OBJ/c" "$OBJ/cpp" "$OBJ/shim"
# macOS has no <malloc.h> (LovyanGFX's arduino_default platform includes it).
[ -f "$OBJ/shim/malloc.h" ] || printf '#pragma once\n#include <stdlib.h>\n' > "$OBJ/shim/malloc.h"

DEFS="-DARDUINO=10819 -DLGFX_USE_V1 -DARDUINOJSON_ENABLE_PROGMEM=0 -DARDUINOJSON_ENABLE_ARDUINO_STREAM=0 -DARDUINOJSON_ENABLE_ARDUINO_PRINT=0"
INC="-I$HERE/stubs -I$OBJ/shim -I$ROOT/include -I$HERE -I$LGFX -I$LIBD/ArduinoJson/src"
CXXFLAGS="-std=gnu++17 -O2 -w $DEFS $INC ${SIM_CXXFLAGS:-}"
CFLAGS="-O2 -w -I$OBJ/shim"

# C sources: compiled without ARDUINO (their pgmspace.h would pull in the C++ Arduino stub).
U="$LGFX/lgfx/utility"
CSRC=("$U/lgfx_qrcode.c" "$U/lgfx_miniz.c" "$U/lgfx_pngle.c" "$U/lgfx_tjpgd.c" "$U/lgfx_qoi.c"
      "$LGFX/lgfx/Fonts/IPA/lgfx_font_japan.c")
for f in "$LGFX"/lgfx/Fonts/efont/*.c; do CSRC+=("$f"); done

SRC=("$HERE/sim_main.cpp" "$HERE/sim_runtime.cpp" "$HERE/lgfx_extra.cpp")
for f in ui/app ui/canvas ui/radar_view ui/screens ui/status_screens ui/theme ui/touch ui/traffic \
         services/settings services/airport_store services/airport_lookup services/adsb_client \
         services/device_code data/large_airports_data hardware/display_font services/airport_search \
         data/airport_index_data ui/search_screen ui/detail_screen; do
  SRC+=("$ROOT/src/$f.cpp")
done
SRC+=("$LGFX/lgfx/v1/LGFXBase.cpp" "$LGFX/lgfx/v1/lgfx_fonts.cpp" "$LGFX/lgfx/v1/lgfx_v1.cpp")

objname() { echo "$1" | sed -e "s|^$ROOT/||" -e 's|[/.]|_|g'; }

pids=()
OBJS=()
build_one() {  # $1 = compiler, $2 = flags, $3 = source, $4 = object
  if [ ! -f "$4" ] || [ "$3" -nt "$4" ]; then
    $1 $2 -c "$3" -o "$4"
  fi
}
for f in "${CSRC[@]}"; do
  o="$OBJ/c/$(basename "$f" .c).o"; OBJS+=("$o")
  build_one "$CC" "$CFLAGS" "$f" "$o" &
  pids+=($!)
  if [ "${#pids[@]}" -ge "$JOBS" ]; then wait "${pids[0]}"; pids=("${pids[@]:1}"); fi
done
for f in "${SRC[@]}"; do
  o="$OBJ/cpp/$(objname "$f").o"; OBJS+=("$o")
  # Always rebuild firmware/sim sources (headers change); LovyanGFX objects are cached.
  case "$f" in "$LGFX"/*) ;; *) rm -f "$o" ;; esac
  build_one "$CXX" "$CXXFLAGS" "$f" "$o" &
  pids+=($!)
  if [ "${#pids[@]}" -ge "$JOBS" ]; then wait "${pids[0]}"; pids=("${pids[@]:1}"); fi
done
fail=0
for p in "${pids[@]}"; do wait "$p" || fail=1; done
[ "$fail" = 0 ] || { echo "compile failed" >&2; exit 1; }

$CXX -o "$HERE/plane_radar_sim" "${OBJS[@]}" -lpthread
echo "built $HERE/plane_radar_sim"
