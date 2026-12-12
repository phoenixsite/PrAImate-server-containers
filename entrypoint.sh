#!/bin/sh
set -eu

mkdir -p -m 700 "$HOME" "$PRAIMATE_HOME"

if [ "${1:-}" = server ]; then
    set -- "$@" --listen "$PRAIMATE_REMOTE_LISTEN"
    if [ "${PRAIMATE_INITIALIZE_DB:-0}" = 1 ]; then
        set -- "$@" --initialize-db
    fi
    if [ "${PRAIMATE_PAIR:-0}" = 1 ]; then
        set -- "$@" --pair
    fi
fi

exec /opt/praimate/praimate "$@"
