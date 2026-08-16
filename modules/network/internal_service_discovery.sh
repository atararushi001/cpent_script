#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Internal Service Discovery
#
# Usage:
#   ./internal_service_discovery.sh <HOST_FILE> <OUTPUT_DIR>
#
# HOST_FILE should contain one authorized IP/hostname per line.
# Enumeration only; does not exploit discovered services.
# ============================================================

set -u
set -o pipefail

HOST_FILE="${1:-}"
OUT="${2:-}"

if [[ -z "$HOST_FILE" || -z "$OUT" ]]; then
    echo "Usage: $0 <HOST_FILE> <OUTPUT_DIR>"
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
echo "              INTERNAL SERVICE DISCOVERY"
echo "============================================================"
echo -e "${NC}"
echo "Hosts : $HOST_FILE"
echo "Output: $OUT"
echo

if [[ ! -f "$HOST_FILE" ]]; then
    warn "Host file not found."
    exit 1
fi

if ! command -v nmap >/dev/null 2>&1; then
    warn "nmap is required."
    exit 1
fi

HOSTS="$OUT/normalized_hosts.txt"

grep -E \
    '^[A-Za-z0-9_.:-]+$' \
    "$HOST_FILE" |
    sort -u > "$HOSTS"

if [[ ! -s "$HOSTS" ]]; then
    warn "No valid hosts found."
    exit 0
fi

log "Running service/version discovery against listed internal hosts..."

nmap \
    -Pn \
    -n \
    -sV \
    --open \
    -T3 \
    -iL "$HOSTS" \
    -oA "$OUT/internal_services" \
    2>&1 || true

log "Creating service inventory..."

{
    echo "============================================================"
    echo "INTERNAL SERVICE INVENTORY"
    echo "============================================================"

    grep -E \
        '^[0-9]+/tcp[[:space:]]+open|^[0-9]+/udp[[:space:]]+open' \
        "$OUT/internal_services.nmap" \
        2>/dev/null |
        head -n 5000 || true

} > "$OUT/service_inventory.txt"

{
    echo "============================================================"
    echo "       INTERNAL SERVICE DISCOVERY SUMMARY"
    echo "============================================================"
    echo "Date: $(date)"
    echo
    echo "Hosts scanned:"
    cat "$HOSTS"
    echo
    echo "Open services:"
    cat "$OUT/service_inventory.txt"
    echo
    echo "Interesting service indicators:"
    grep -Ehi \
        'ssh|ftp|http|https|smb|microsoft-ds|netbios|ldap|kerberos|rdp|winrm|mysql|mariadb|postgres|redis|mongodb|nfs|snmp|smtp|dns|telnet|vnc|docker' \
        "$OUT/internal_services.nmap" \
        2>/dev/null |
        head -n 2000 || true
    echo
    echo "IMPORTANT:"
    echo "Only scan hosts and networks explicitly authorized by the"
    echo "assessment scope."
    echo
    echo "Collected files:"
    find "$OUT" -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | sort
    echo
    echo "============================================================"

} > "$OUT/INTERNAL_SERVICE_SUMMARY.txt"

ok "Internal service discovery completed."
ok "Results: $OUT"