/*
 * Prompt-to-game native runtime harness.
 *
 * Embeds Janet (via the amalgamated janet.c), sets up the module search path
 * so a game can `(use ../_raylib)`, then loads and runs a .janet game source
 * from disk. The game's (main) function drives the window/loop.
 *
 * Raylib symbols are expected in the MAIN BINARY (statically linked libraylib.a),
 * so the games' (ffi/context nil) resolves them without any runtime .so.
 *
 * Usage: build/game <path-to-game.janet> [raylib-lib-path]
 *   raylib-lib-path  - optional override passed to the game as JANET_RAYLIB_LIB
 *                      (nil by default = bind against main binary).
 */

#define _GNU_SOURCE
#include <janet.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <libgen.h>
#include <limits.h>
#include <unistd.h>
#include <sys/param.h>

static int run_source(JanetTable *env, const char *src, const char *name) {
    Janet out;
    int rc = janet_dostring(env, src, name, &out);
    if (rc != 0) {
        fprintf(stderr, "runtime error in %s:\n  ", name);
        JanetString desc = janet_description(out);
        fwrite(desc, 1, janet_string_length(desc), stderr);
        fprintf(stderr, "\n");
    }
    return rc;
}

int main(int argc, char **argv) {
    if (argc < 2) {
        fprintf(stderr, "usage: %s <game.janet> [raylib-lib-path]\n", argv[0]);
        return 1;
    }
    const char *game_path = argv[1];
    const char *raylib_lib = argc > 2 ? argv[2] : NULL;

    /* Resolve the game file's directory so (use ../_raylib) resolves. */
    char game_path_buf[PATH_MAX];
    if (!realpath(game_path, game_path_buf)) {
        fprintf(stderr, "cannot resolve %s: %s\n", game_path, strerror(errno));
        return 1;
    }
    char dir_buf[PATH_MAX];
    strncpy(dir_buf, game_path_buf, PATH_MAX);
    char *game_dir = dirname(dir_buf);
    /* parent of the game dir is where _raylib.janet lives (games/...) */
    char parent_buf[PATH_MAX];
    strncpy(parent_buf, game_dir, PATH_MAX);
    char *parent_dir = dirname(parent_buf);

    /* Read the game source. */
    FILE *f = fopen(game_path_buf, "rb");
    if (!f) {
        fprintf(stderr, "cannot open %s: %s\n", game_path_buf, strerror(errno));
        return 1;
    }
    fseek(f, 0, SEEK_END);
    long len = ftell(f);
    fseek(f, 0, SEEK_SET);
    char *src = (char *)malloc((size_t)len + 1);
    if (!src) { fprintf(stderr, "out of memory\n"); fclose(f); return 1; }
    if ((long)fread(src, 1, (size_t)len, f) != len) {
        fprintf(stderr, "short read of %s\n", game_path_buf);
        free(src); fclose(f); janet_deinit(); return 1;
    }
    src[len] = 0;
    fclose(f);

    janet_init();
    JanetTable *env = janet_core_env(NULL);

    /* Preamble: publish the paths the game's (use ../_raylib) and
     * (ffi/context ...) rely on. We build it from C so it can't be fooled by
     * the game source. */
    char preamble[PATH_MAX * 4];
    int n = snprintf(preamble, sizeof(preamble),
        "(setdyn :current-file \"%s\")\n"
        "(setdyn *syspath* \"%s\")\n"
        "%s%s%s",
        game_path_buf,
        parent_dir,
        raylib_lib ? "(setdyn :raylib-lib \"" : "",
        raylib_lib ? raylib_lib : "",
        raylib_lib ? "\")\n" : "");
    if (n < 0 || (size_t)n >= sizeof(preamble)) {
        fprintf(stderr, "path too long\n"); free(src); janet_deinit(); return 1;
    }

    int rc = run_source(env, preamble, "<preamble>");
    if (rc == 0) {
        rc = run_source(env, src, game_path_buf);
    }

    free(src);
    janet_deinit();
    return rc ? 1 : 0;
}
