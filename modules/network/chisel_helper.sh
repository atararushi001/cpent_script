#!/usr/bin/env bash

# CPENT Toolkit - Chisel Command Helper
# Authorized lab/assessment environments only.
# Generates commands for a manually controlled tunnel; does not execute them.

set -u

usage() {
    cat <<'EOF'
Usage:
  ./chisel_helper.sh server <BIND_PORT>
  ./chisel_helper.sh client <SERVER_HOST> <SERVER_PORT> <LOCAL_PORT> <TARGET_HOST> <TARGET_PORT>
  ./chisel_helper.sh socks   <SERVER_HOST> <SERVER_PORT> <SOCKS_PORT>

Examples:
  Server:
    chisel server --reverse --port 8000

  Reverse local port:
    chisel client 10.10.10.5:8000 R:8080:10.10.20.10:80

  SOCKS:
    chisel client 10.10.10.5:8000 R:1080:socks
EOF
}

MODE="${1:-}"
shift || true

case "$MODE" in
    server)
        [[ $# -eq 1 ]] || { usage; exit 1; }
        printf 'chisel server --reverse --port %s\n' "$1"
        ;;
    client)
        [[ $# -eq 5 ]] || { usage; exit 1; }
        SERVER="$1"; SPORT="$2"; LPORT="$3"; THOST="$4"; TPORT="$5"
        printf 'chisel client %s:%s R:%s:%s:%s\n' "$SERVER" "$SPORT" "$LPORT" "$THOST" "$TPORT"
        ;;
    socks)
        [[ $# -eq 3 ]] || { usage; exit 1; }
        SERVER="$1"; SPORT="$2"; SOCKS="$3"
        printf 'chisel client %s:%s R:%s:socks\n' "$SERVER" "$SPORT" "$SOCKS"
        ;;
    *)
        usage
        exit 1
        ;;
esac