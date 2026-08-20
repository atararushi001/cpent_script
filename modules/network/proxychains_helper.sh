#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Proxychains Configuration Helper
#
# Usage:
#   ./proxychains_helper.sh <OUTPUT_CONFIG> [SOCKS_HOST] [SOCKS_PORT] [MODE]
#
# Modes:
#   strict  - strict_chain (default, fails if any proxy fails)
#   dynamic - dynamic_chain (skips dead proxies, great for multi-hop)
#   random  - random_chain
#
# Authorized lab/assessment environments only.
# ============================================================

set -u

OUT="${1:-}"
SOCKS_HOST="${2:-127.0.0.1}"
SOCKS_PORT="${3:-1080}"
MODE="${4:-strict}"

if [[ -z "$OUT" ]]; then
    echo "Usage: $0 <OUTPUT_CONFIG> [SOCKS_HOST] [SOCKS_PORT] [MODE]"
    echo "  Modes: strict (default) | dynamic | random"
    echo "Example: $0 ./proxychains_cpent.conf 127.0.0.1 1080 dynamic"
    exit 1
fi

mkdir -p "$(dirname "$OUT")"

CHAIN_DIRECTIVE="strict_chain"
if [[ "$MODE" == "dynamic" ]]; then
    CHAIN_DIRECTIVE="dynamic_chain"
elif [[ "$MODE" == "random" ]]; then
    CHAIN_DIRECTIVE="random_chain"
fi

cat > "$OUT" <<EOF
# CPENT temporary proxychains configuration
# Generated: $(date)

$CHAIN_DIRECTIVE
proxy_dns
tcp_read_time_out 15000
tcp_connect_time_out 8000

[ProxyList]
socks5 $SOCKS_HOST $SOCKS_PORT
EOF

echo "[+] Proxychains configuration created: $OUT"
echo
echo "Reliability & Usage Tips for CPENT:"
echo "1. Run commands via: proxychains4 -q -f $OUT <command>"
echo "2. Nmap over SOCKS MUST use TCP connect & no ping:"
echo "   proxychains4 -q -f $OUT nmap -sT -Pn -p 445,3389,80 172.16.20.0/24"
echo "3. For multi-hop double pivoting, add additional proxy lines to [ProxyList]:"
echo "   socks5 127.0.0.1 1080"
echo "   socks5 127.0.0.1 1081"