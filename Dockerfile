FROM docker.io/library/debian:trixie-slim AS release

RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl \
    && rm -rf /var/lib/apt/lists/*

ARG PRAIMATE_VERSION=1.3.16
WORKDIR /tmp/release
RUN set -eu; \
    case "$PRAIMATE_VERSION" in \
        v[0-9]*|server-v[0-9]*) tag="$PRAIMATE_VERSION" ;; \
        [0-9]*) tag="v$PRAIMATE_VERSION" ;; \
        *) echo "Invalid PRAIMATE_VERSION" >&2; exit 1 ;; \
    esac; \
    arch="$(dpkg --print-architecture)"; \
    case "$arch" in amd64|arm64) ;; *) echo "Unsupported architecture: $arch" >&2; exit 1 ;; esac; \
    archive="praimate-server-linux-$arch.tar.gz"; \
    url="https://github.com/sPROFFEs/PrAImate/releases/download/$tag"; \
    curl -fsSL --retry 3 "$url/SHA256SUMS" -o SHA256SUMS; \
    curl -fsSL --retry 3 "$url/$archive" -o "$archive"; \
    awk -v asset="$archive" '$2 == asset || $2 == "*" asset' SHA256SUMS > asset.sha256; \
    sha256sum -c asset.sha256; \
    tar -xzf "$archive" --no-same-owner; \
    mv "linux-$arch" /opt/praimate; \
    test -x /opt/praimate/praimate; \
    test -x /opt/praimate/praimate-gui

FROM docker.io/library/debian:trixie-slim

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates git libgtk-3-0t64 libwebkit2gtk-4.1-0 \
    && rm -rf /var/lib/apt/lists/*

RUN groupadd --gid 10001 praimate \
    && useradd --uid 10001 --gid 10001 --home-dir /data/home --no-create-home praimate \
    && install -d -o 10001 -g 10001 /data /workspace

ARG PRAIMATE_CLI_PACKAGES=""
RUN set -eu; \
    if [ -n "$PRAIMATE_CLI_PACKAGES" ]; then \
        apt-get update; \
        apt-get install -y --no-install-recommends nodejs npm; \
        rm -rf /var/lib/apt/lists/*; \
        set -f; \
        npm install --global --no-audit --no-fund -- $PRAIMATE_CLI_PACKAGES; \
        npm cache clean --force; \
    fi

COPY --from=release /opt/praimate /opt/praimate
COPY --chmod=755 entrypoint.sh /usr/local/bin/praimate-entrypoint

ENV PATH="/opt/praimate:${PATH}" \
    HOME=/data/home \
    PRAIMATE_HOME=/data/profile \
    PRAIMATE_REMOTE_LISTEN=127.0.0.1:8844

WORKDIR /workspace
USER 10001:10001
ENTRYPOINT ["/usr/local/bin/praimate-entrypoint"]
CMD ["server"]
