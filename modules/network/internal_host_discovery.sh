#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Internal Host Discovery
#
# Usage:
#   ./internal_host_discovery.sh <CIDR> <OUTPUT_DIR>
#
# Example:
#   ./internal_host_discovery.sh 10.10.20.0/24 output/internal
#
# Authorized assessment/lab environments only.
# Performs host discovery only; does not exploit services.
# ============================================================

set -u
set -o pipefail

CIDR="${1:-}"
OUT="${2:-}"

if [[ -z "$CIDR" || -z "$OUT" ]]; then
    echo "Usage: $0 <CIDR> <OUTPUT_DIR>"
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
echo "                INTERNAL HOST DISCOVERY"
echo "============================================================"
echo -e "${NC}"
echo "Network: $CIDR"
echo "Output : $OUT"
echo

if ! command -v nmap >/dev/null 2>&1; then
    warn "nmap is required."
    exit 1
fi

log "Performing host discovery..."

nmap -sn -n "$CIDR" \
    -oG "$OUT/hosts.gnmap" \
    -oN "$OUT/hosts.txt" \
    2>&1 || true

log "Extracting live hosts..."

awk '/Status: Up/{print $2}' "$OUT/hosts.gnmap" |
    sort -u > "$OUT/live_hosts.txt"

COUNT="$(wc -l < "$OUT/live_hosts.txt" 2>/dev/null || echo 0)"

{
    echo "============================================================"
    echo "          INTERNAL HOST DISCOVERY SUMMARY"
    echo "============================================================"
    echo "Network: $CIDR"
    echo "Date: $(date)"
    echo
    echo "Live hosts: $COUNT"
    echo
    cat "$OUT/live_hosts.txt"
    echo
    echo "IMPORTANT:"
    echo "Only scan internal ranges explicitly included in the"
    echo "assessment scope. This module performs host discovery only."
    echo
    echo "Collected files:"
    find "$OUT" -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | sort
    echo
    echo "============================================================"
} > "$OUT/INTERNAL_DISCOVERY_SUMMARY.txt"

ok "Internal host discovery completed."
ok "Live hosts found: $COUNT"
ok "Results: $OUT"