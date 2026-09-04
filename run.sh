#!/usr/bin/env bash
# Prompt-To-Game service launcher (Janet all-the-way)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL="/data/janet-raylib-games-install"

export JANET_PATH="$ROOT/src:$INSTALL/lib/janet"
export LD_LIBRARY_PATH="$INSTALL/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export PROJECT_ROOT="$ROOT"

PORT="${PORT:-8080}"
JANET="$INSTALL/bin/janet"

exec "$JANET" "$ROOT/src/server.janet" "$PORT" "$@"
