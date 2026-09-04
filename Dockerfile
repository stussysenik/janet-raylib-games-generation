# Prompt-To-Game service
# Usage: docker compose up -d
# Then open http://localhost:8080

FROM debian:bookworm-slim AS builder

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    git \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# Build Janet from source (v1.42.5)
ARG JANET_VERSION=1.42.5
WORKDIR /tmp/janet-src
RUN git clone --depth 1 --branch v${JANET_VERSION} \
    https://github.com/janet-lang/janet.git . \
    && make -j$(nproc) \
    && make install PREFIX=/opt/janet

# --- Runtime stage ---
FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    libjansson4 \
    && rm -rf /var/lib/apt/lists/*

COPY --from=builder /opt/janet /opt/janet

ENV JANET_PATH=""
ENV LD_LIBRARY_PATH="/opt/janet/lib"
ENV PROJECT_ROOT="/app"

WORKDIR /app
COPY . .

# Prepend our src/ to JANET_PATH via the launcher
ENV JANET_PATH="/app/src:/opt/janet/lib/janet"

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD curl -f http://127.0.0.1:8080/api/health || exit 1

ENTRYPOINT ["/opt/janet/bin/janet"]
CMD ["src/server.janet", "8080"]
