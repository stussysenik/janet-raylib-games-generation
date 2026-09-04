# Shared Raylib 5.x FFI bindings for the prompt-to-game templates.
# Every game.janet starts with `(dofile "../_raylib.janet")`.
#
# Design notes:
#   - (ffi/context ...) uses :lazy true, so symbol resolution is deferred to the
#     first call. This lets Janet LOAD and PARSE these files without libraylib
#     present (handy for syntax-checking in CI); the real .so is pulled in by
#     the build pipeline (native gcc or emscripten).
#   - Structs (Color, Vector2, Rectangle) are passed to C as tuples via
#     (ffi/write) and read back the same way.
#   - The actual libraylib.so exports the standard names (InitWindow,
#     CloseWindow, ...). Some vendored headers rename them (rlCloseWindow); we
#     bind to the standard names a real shared library provides.

# --- resolve the native library -------------------------------------------
# Default: bind against the MAIN BINARY (ffi/context nil). When raylib is
# statically linked into the game executable, all raylib symbols live in the
# main binary's symbol table — no external .so is needed at runtime. This is how
# the native build pipeline links (libraylib.a + janet + game -> single binary).
#
# Override with JANET_RAYLIB_LIB for the rare case of dynamic linking, or for
# emscripten web builds where symbols come from a side module.
#
# With :lazy true the symbol lookup is deferred to the first binding call, so
# this file LOADS and PARSES even without any raylib present — the real symbols
# are supplied by the build pipeline (native gcc static link or emscripten).
(def raylib-lib
  (if-let [override (os/getenv "JANET_RAYLIB_LIB")]
    override
    nil))                                  # nil = main binary

(ffi/context raylib-lib :lazy true)

# --- struct types ----------------------------------------------------------
(def Color (ffi/struct :uint8 :uint8 :uint8 :uint8))
(def Vector2 (ffi/struct :float :float))
(def Rectangle (ffi/struct :float :float :float :float))

# --- helpers: build tuples from friendly args ------------------------------
# Color from r,g,b (alpha defaults to 255)
(defn color [r g b &opt a]
  (tuple r g b (or a 255)))

# Color from a hex string like "#ec4899" or "ec4899"
(defn hex-color [hex]
  (def h (if (string/has-prefix? "#" hex) (string/slice hex 1) hex))
  (def r (scan-number (string/slice h 0 2) 16))
  (def g (scan-number (string/slice h 2 4) 16))
  (def b (scan-number (string/slice h 4 6) 16))
  (color (or r 0) (or g 0) (or b 0)))

(defn vec2 [x y] (tuple x y))
(defn rect [x y w h] (tuple x y w h))

# clamp a value between lo and hi
(defn clamp [v lo hi] (max lo (min hi v)))

# --- window / lifecycle ----------------------------------------------------
# NOTE: this vendored raylib (rcore.c) exports a few symbols with an `rl`
# prefix. We bind the standard Janet-friendly name to the real C symbol via
# ffi/defbind-alias (name=c-symbol, alias=janet-name).
(ffi/defbind InitWindow :void [width :int height :int title :string])
(ffi/defbind-alias rlCloseWindow CloseWindow :void [])
(ffi/defbind WindowShouldClose :bool [])
(ffi/defbind SetTargetFPS :void [fps :int])

# --- frame -----------------------------------------------------------------
(ffi/defbind BeginDrawing :void [])
(ffi/defbind EndDrawing :void [])
(ffi/defbind ClearBackground :void [c Color])
(ffi/defbind DrawFPS :void [x :int y :int])

# --- input -----------------------------------------------------------------
(ffi/defbind IsKeyDown :bool [k :int])
(ffi/defbind IsKeyPressed :bool [k :int])
(ffi/defbind GetMousePosition :Vector2 [])
(ffi/defbind GetFrameTime :float [])
(ffi/defbind GetTime :double [])
(ffi/defbind GetRandomValue :int [mn :int mx :int])
(ffi/defbind GetScreenWidth :int [])
(ffi/defbind GetScreenHeight :int [])

# --- 2d primitives ---------------------------------------------------------
(ffi/defbind DrawRectangle :void [x :int y :int w :int h :int c Color])
(ffi/defbind DrawRectangleRec :void [r Rectangle c Color])
(ffi/defbind DrawRectangleLines :void [x :int y :int w :int h :int c Color])
(ffi/defbind DrawCircle :void [cx :int cy :int radius :float c Color])
(ffi/defbind DrawCircleV :void [center Vector2 radius :float c Color])
(ffi/defbind DrawLine :void [x1 :int y1 :int x2 :int y2 :int c Color])
(ffi/defbind-alias rlDrawText DrawText :void [text :string x :int y :int size :int c Color])

# --- collision -------------------------------------------------------------
(ffi/defbind CheckCollisionRecs :bool [a Rectangle b Rectangle])
(ffi/defbind CheckCollisionCircleRec :bool [center Vector2 radius :float r Rectangle])

# --- key constants (raylib 5.x) --------------------------------------------
(def KEY_LEFT 263)
(def KEY_RIGHT 262)
(def KEY_UP 265)
(def KEY_DOWN 264)
(def KEY_SPACE 32)
(def KEY_ENTER 257)
(def KEY_ESCAPE 256)
(def KEY_R 82)
(def KEY_W 87)
(def KEY_A 65)
(def KEY_S 83)
(def KEY_D 68)
(def KEY_P 80)

# --- basic palette ---------------------------------------------------------
(def RAYWHITE (color 245 245 245))
(def BLACK     (color 0 0 0))
(def WHITE     (color 255 255 255))
(def DARKGRAY  (color 40 40 40))
(def LIGHTGRAY (color 200 200 200))
