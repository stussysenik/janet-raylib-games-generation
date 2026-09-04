# Prompt To Game

Turn a sentence into a playable game. A marketplace + generation service where
you describe a game in plain language and get back a real, buildable game —
native binary or WASM web build, always under 30 MB.

Built with [Janet](https://janet-lang.org/) (a Lisp dialect) and
[Raylib](https://www.raylib.com/). The entire stack — server, router, generator,
store, frontend — is written in Janet. No Node, no Python, no build step.

## How it works

1. **Prompt** — describe the game in plain language.
2. **Match** — your words are scored against a catalog of battle-tested templates
   using keyword extraction (genres + mechanics).
3. **Parameterize** — colors, speed, density, enemy count are derived from your
   prompt length and word choice.
4. **Build** — native binary (static link of Janet + Raylib) or web (WASM), always
   under 30 MB.

Optionally, when `JANETGEN_LLM_API_KEY` is set, an LLM enriches the generated
source with prompt-specific behavior and polish.

## Quick start

```bash
bash run.sh           # starts on http://127.0.0.1:8080
# or
PORT=3000 bash run.sh # custom port
```

Then open http://127.0.0.1:8080 in a browser.

### Prerequisites

- A Janet installation (tested with 1.42.x) at `/data/janet-raylib-games-install`
  or set `JANET_PATH` to include your Janet lib directory.
- For native builds: `gcc`, X11/OpenGL dev headers, and raylib source.

## API

| Method | Path | Description |
|--------|------|-------------|
| GET | `/api/health` | Service status, template count, LLM availability |
| GET | `/api/templates` | List all templates (optional `?q=` search) |
| GET | `/api/templates/:id` | Get one template |
| POST | `/api/generate` | Body is the plain-text prompt; returns the generated game |
| GET | `/api/games` | List all generated games |
| GET | `/api/games/:id` | Get one generated game |
| GET | `/api/games/:id/source` | View the generated Janet source |

### Example

```bash
# Generate a game
curl -X POST http://127.0.0.1:8080/api/generate \
  -d "a snake arcade game"

# View source
curl http://127.0.0.1:8080/api/games/gen_1/source
```

## LLM enrichment (optional)

Set these environment variables to enable Layer 2 enrichment:

```bash
export JANETGEN_LLM_API_KEY="sk-ant-..."     # Anthropic key (or any OpenAI-compatible API)
export JANETGEN_LLM_BASE_URL="..."            # optional, defaults to Anthropic
```

The LLM receives the base template source + your prompt and returns modified
Janet code. Falls back silently to the deterministic template on any failure.

## Project structure

```
src/
  server.janet     # HTTP server, routing, static file serving, API handlers
  router.janet     # Method+path router with :param captures
  store.janet      # In-memory template catalog + generated game store
  generator.janet  # Prompt classification, template selection, parameterization,
                   # optional LLM enrichment
  http.janet       # PEG-based HTTP request parsing + response serialization
games/
  _raylib.janet    # Shared Raylib 5.x FFI bindings
  pong/game.janet, snake/game.janet, dodger/game.janet, platformer/game.janet
web/
  index.html       # Landing page + generator UI
  css/style.css    # Light theme
  js/app.js        # Frontend (vanilla JS, talks to the Janet API)
build/
  main.c           # C harness embedding Janet for native builds
scripts/
  build-native.sh  # Compiles a game.janet into a static <30 MB binary
run.sh             # Service launcher
```

## License

MIT
