#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Route Enumeration
#
# Usage:
#   ./route_enum.sh <OUTPUT_DIR>
#
# Run from an authorized shell on an assessment/lab host.
# Enumeration only - does not establish tunnels or pivot.
# ============================================================

set -u
set -o pipefail

OUT="${1:-}"

if [[ -z "$OUT" ]]; then
    echo "Usage: $0 <OUTPUT_DIR>"
    exit 1
fi

mkdir -p "$OUT"

BLUE='\033[0;34m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

log(){ echo -e "${BLUE}[*]${NC} $1"; }
ok(){ echo -e "${GREEN}[+]${NC} $1"; }
warn(){ echo -e "${YELLOW}[!]${NC} $1"; }

echo -e "${CYAN}"
echo "============================================================"
echo "                    ROUTE ENUMERATION"
echo "============================================================"
echo -e "${NC}"

log "Collecting interfaces..."

{
    echo "=== INTERFACES ==="
    if command -v ip >/dev/null 2>&1; then
        ip -br addr
        echo
        ip -details link
    elif command -v ifconfig >/dev/null 2>&1; then
        ifconfig -a
    fi

    echo
    echo "=== ROUTES ==="
    if command -v ip >/dev/null 2>&1; then
        ip route
        echo
        echo "=== IPv6 ROUTES ==="
        ip -6 route
    elif command -v route >/dev/null 2>&1; then
        route -n
    fi

    echo
    echo "=== NEIGHBORS / ARP ==="
    if command -v ip >/dev/null 2>&1; then
        ip neigh
    elif command -v arp >/dev/null 2>&1; then
        arp -a
    fi

    echo
    echo "=== DNS ==="
    cat /etc/resolv.conf 2>/dev/null || true

} > "$OUT/route_inventory.txt" 2>&1

log "Checking for common tunnel/VPN interfaces..."

{
    echo "=== POSSIBLE VPN/TUNNEL INTERFACES ==="

    if command -v ip >/dev/null 2>&1; then
        ip -br link |
            grep -Ei 'tun|tap|wg|ppp|vpn|zt|tailscale' || true
    fi

    echo
    echo "=== TUN/TAP DEVICES ==="
    ls -l /dev/net/tun 2>/dev/null || true

    echo
    echo "=== COMMON VPN PROCESSES ==="
    ps aux 2>/dev/null |
        grep -Ei 'openvpn|wireguard|wg-quick|tailscaled|strongswan|charon|pppd' |
        grep -v grep || true

} > "$OUT/tunnel_indicators.txt" 2>&1

log "Extracting reachable network ranges..."

{
    echo "=== IPv4 ROUTES ==="

    if command -v ip >/dev/null 2>&1; then
        ip -4 route |
            awk '{print $1}' |
            grep -E '/' |
            sort -u
    fi

    echo
    echo "=== IPv6 ROUTES ==="

    if command -v ip >/dev/null 2>&1; then
        ip -6 route |
            awk '{print $1}' |
            grep -E ':' |
            sort -u
    fi

} > "$OUT/reachable_networks.txt"

{
    echo "============================================================"
    echo "ROUTE ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Hostname: $(hostname 2>/dev/null || true)"
    echo "User: $(id 2>/dev/null || true)"
    echo "Date: $(date)"
    echo

    echo "Reachable networks:"
    cat "$OUT/reachable_networks.txt"

    echo
    echo "Tunnel/VPN indicators:"
    cat "$OUT/tunnel_indicators.txt"

    echo
    echo "IMPORTANT:"
    echo "This module identifies routes and potential internal networks."
    echo "It does not establish tunnels, scan internal networks, or"
    echo "perform pivoting automatically."
    echo
    echo "Collected files:"
    find "$OUT" -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | sort

    echo
    echo "============================================================"

} > "$OUT/ROUTE_ENUM_SUMMARY.txt"

ok "Route enumeration completed."
ok "Results: $OUT"