# syntax=docker/dockerfile:1

##############################
# Stage 1: build the server  #
##############################
FROM debian:bookworm AS builder

# Build dependencies (see README.md: OpenSSL, zlib, C++17 compiler, gperf, CMake).
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        build-essential \
        cmake \
        gperf \
        git \
        libssl-dev \
        zlib1g-dev \
        ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /src

# Copy only what the build needs, so that changing Docker/entrypoint files does
# not invalidate the (expensive) compilation cache. The `td` submodule must be
# initialized first:  git submodule update --init --recursive
COPY CMakeLists.txt ./
COPY td ./td
COPY telegram-bot-api ./telegram-bot-api

# Configure + build with release optimizations plus debug symbols, then install
# an unstripped binary to /out (stripping would discard the debug symbols).
RUN cmake -S . -B build -DCMAKE_BUILD_TYPE=RelWithDebInfo \
    && cmake --build build --target telegram-bot-api -j"$(nproc)" \
    && cmake --install build --prefix /out

##############################
# Stage 2: minimal runtime   #
##############################
FROM debian:bookworm-slim AS runtime

# Only the shared libraries the server links against at runtime
# (libssl.so/libcrypto.so, libz.so, libstdc++.so + libgcc_s.so).
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        libssl3 \
        zlib1g \
        libstdc++6 \
        ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --system telegram \
    && useradd --system --gid telegram --home-dir /var/lib/telegram-bot-api \
        --shell /usr/sbin/nologin telegram \
    && mkdir -p /var/lib/telegram-bot-api \
    && chown -R telegram:telegram /var/lib/telegram-bot-api

COPY --from=builder /out/bin/telegram-bot-api /usr/local/bin/telegram-bot-api
COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
RUN chmod +x /usr/local/bin/docker-entrypoint.sh

# Sensible defaults; every value can be overridden at runtime.
ENV TELEGRAM_DIR=/var/lib/telegram-bot-api \
    TELEGRAM_HTTP_PORT=8081

VOLUME ["/var/lib/telegram-bot-api"]
EXPOSE 8081

USER telegram
WORKDIR /var/lib/telegram-bot-api

# Simple TCP liveness probe using bash's built-in /dev/tcp (no extra packages).
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
    CMD bash -c 'exec 3<>/dev/tcp/127.0.0.1/${TELEGRAM_HTTP_PORT:-8081}' || exit 1

ENTRYPOINT ["docker-entrypoint.sh"]
