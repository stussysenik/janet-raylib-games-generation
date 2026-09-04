#!/usr/bin/env bash
# Native build: compile a prompt-to-game .janet into a self-contained binary.
#
# Usage: scripts/build-native.sh <game.janet> [out-binary]
#   game.janet   - path to the game source (e.g. games/pong/game.janet)
#   out-binary   - optional output path (default: builds/<name>)
#
# The binary statically links Janet + libraylib.a, so it needs no runtime
# .so. Enforces the <30 MB size limit (the product requirement).
#
# Prerequisites (native):
#   - gcc, ar, make
#   - X11 + OpenGL dev headers (for the vendored GLFW/raylib)
#   - Janet source tree at $JANET_SRC (defaults alongside this project)
#
# If libraylib.a isn't already cached in .lib/raylib/, it's built from the
# vendored raylib source (RAYLIB_SRC).

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
JANET_SRC="${JANET_SRC:-/tmp/janet-1.42.0}"
RAYLIB_SRC="${RAYLIB_SRC:-/data/archive-backup/linux-screen-recording/vendor/naylib/src/raylib}"
LIB_DIR="$ROOT/.lib/raylib"
BUILD_DIR="$ROOT/build"
SIZE_LIMIT_BYTES=$((30 * 1024 * 1024))

game="${1:-}"
out="${2:-}"
if [[ -z "$game" ]]; then
  echo "usage: $0 <game.janet> [out-binary]" >&2
  exit 1
fi
if [[ ! -f "$game" ]]; then
  echo "game not found: $game" >&2
  exit 1
fi
game="$(realpath "$game")"
name="$(basename "$(dirname "$game")")"
if [[ -z "$out" ]]; then
  out="$BUILD_DIR/$name"
fi
mkdir -p "$BUILD_DIR" "$LIB_DIR"

echo "==> prompt-to-game native build"
echo "    game:   $game"
echo "    out:    $out"

# --- 1. Build cached libraylib.a (once) -------------------------------------
if [[ ! -f "$LIB_DIR/libraylib.a" ]]; then
  echo "==> building libraylib.a from $RAYLIB_SRC"
  if [[ ! -f "$RAYLIB_SRC/Makefile" ]]; then
    echo "raylib source not found at $RAYLIB_SRC (set RAYLIB_SRC)" >&2
    exit 1
  fi
  pushd "$RAYLIB_SRC" >/dev/null
  make clean >/dev/null 2>&1 || true
  # Compile all core objects (no link step). We only need the .o files.
  make PLATFORM=PLATFORM_DESKTOP_GLFW BUILD_MODE=RELEASE OBJS=1 >/dev/null 2>&1 \
    || make PLATFORM=PLATFORM_DESKTOP_GLFW BUILD_MODE=RELEASE >/dev/null 2>&2 || true
  objs=(rcore.o rshapes.o rtextures.o rtext.o rglfw.o rmodels.o raudio.o)
  if [[ ! -f "${objs[0]}" ]]; then
    echo "raylib object build failed" >&2
    exit 1
  fi
  ar rcs "$LIB_DIR/libraylib.a" "${objs[@]}"
  popd >/dev/null
  echo "    libraylib.a: $(du -h "$LIB_DIR/libraylib.a" | cut -f1)"
else
  echo "    libraylib.a: cached ($(du -h "$LIB_DIR/libraylib.a" | cut -f1))"
fi

# --- 2. Janet amalgamation --------------------------------------------------
if [[ ! -f "$JANET_SRC/build/c/janet.c" ]]; then
  echo "Janet amalgamation not found at $JANET_SRC/build/c/janet.c (set JANET_SRC)" >&2
  exit 1
fi
JANET_C="$JANET_SRC/build/c/janet.c"
JANET_INC="$JANET_SRC/build"
JANET_INC2="$JANET_SRC/src/include"

# --- 3. Compile harness + janet + game --------------------------------------
echo "==> compiling $out"
# We embed the game source at runtime (read from disk), so we only compile
# main.c + janet.c here. The game .janet is loaded by the harness.
# --whole-archive keeps every object in libraylib.a even though the harness
# never calls them directly (they are reached only via Janet FFI at runtime).
# Without it, --gc-sections would discard all raylib code.
# -rdynamic (--export-dynamic) puts every symbol into the .dynsym table so
# that (ffi/context nil) -> dlopen(NULL) -> dlsym can resolve raylib symbols
# that were statically linked from libraylib.a. Without it, dlsym only sees
# a handful of linker-generated symbols and the FFI lookup fails.
gcc -O2 -std=c11 \
  -I"$JANET_INC" -I"$JANET_INC2" \
  "$BUILD_DIR/main.c" "$JANET_C" \
  -o "$out" \
  -Wl,--whole-archive "$LIB_DIR/libraylib.a" -Wl,--no-whole-archive \
  -lGL -lm -lpthread -ldl -lrt -lX11 \
  -rdynamic

# --- 4. Size gate (<30 MB) --------------------------------------------------
size=$(stat -c%s "$out")
echo "==> built: $out ($(numfmt --to=iec-i --suffix=B "$size"))"
if (( size > SIZE_LIMIT_BYTES )); then
  echo "FAIL: binary exceeds 30 MB limit ($size > $SIZE_LIMIT_BYTES)" >&2
  rm -f "$out"
  exit 1
fi
echo "    size OK (under 30 MB)"
