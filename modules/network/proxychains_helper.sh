#!/usr/bin/env bash

# CPENT Toolkit - Proxychains Configuration Helper
# Authorized lab/assessment environments only.
# Creates a standalone configuration file; does not change system config.

set -u

OUT="${1:-}"
SOCKS_HOST="${2:-127.0.0.1}"
SOCKS_PORT="${3:-1080}"

if [[ -z "$OUT" ]]; then
    echo "Usage: $0 <OUTPUT_CONFIG> [SOCKS_HOST] [SOCKS_PORT]"
    exit 1
fi

mkdir -p "$(dirname "$OUT")"

cat > "$OUT" <<EOF
# CPENT temporary proxychains configuration
# Generated: $(date)

strict_chain
proxy_dns

[ProxyList]
socks5 $SOCKS_HOST $SOCKS_PORT
EOF

echo "[+] Proxychains configuration created: $OUT"
echo
echo "Use explicitly in an authorized environment:"
echo "proxychains4 -f $OUT <command>"