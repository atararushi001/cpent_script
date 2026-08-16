#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - HTTP Nmap NSE Enumeration
#
# Usage:
#   ./web_nmap.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Enumeration and vulnerability-detection scripts only.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

WEB_DIR="$TARGET_DIR/web/16_nmap_http"
mkdir -p "$WEB_DIR"

BLUE='\033[0;34m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
RED='\033[0;31m'
NC='\033[0m'

log()  { echo -e "${BLUE}[*]${NC} $1"; }
ok()   { echo -e "${GREEN}[+]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }
err()  { echo -e "${RED}[-]${NC} $1"; }

echo -e "${CYAN}"
echo "============================================================"
echo "                HTTP NMAP NSE ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $WEB_DIR"
echo

if ! command -v nmap >/dev/null 2>&1; then
    err "nmap is not installed."
    exit 1
fi

# ------------------------------------------------------------
# Determine HTTP ports from previous discovery
# ------------------------------------------------------------

PORTS="80,81,443,3000,5000,5001,7001,8000,8008,8080,8081,8088,8443,8888,9000"

DISCOVERY="$TARGET_DIR/web/01_discovery/web_ports.txt"

if [[ -f "$DISCOVERY" ]]; then
    FOUND_PORTS="$(
        grep -E \
            '^[0-9]+/tcp[[:space:]]+open[[:space:]]+' \
            "$DISCOVERY" |
        cut -d/ -f1 |
        tr '\n' ',' |
        sed 's/,$//'
    )"

    if [[ -n "$FOUND_PORTS" ]]; then
        PORTS="$FOUND_PORTS"
    fi
fi

log "HTTP ports: $PORTS"

# ------------------------------------------------------------
# HTTP enumeration
# ------------------------------------------------------------

log "Running HTTP NSE enumeration..."

nmap \
    -Pn \
    -n \
    -sV \
    -p "$PORTS" \
    --script \
        http-title,\
        http-server-header,\
        http-generator,\
        http-methods,\
        http-headers,\
        http-security-headers,\
        http-enum,\
        http-robots.txt,\
        http-sitemap-generator,\
        http-errors,\
        http-auth-finder,\
        http-config-backup \
    "$TARGET" \
    -oN "$WEB_DIR/nmap_http.txt" \
    2>&1 || true

ok "Nmap HTTP enumeration completed."

# ------------------------------------------------------------
# Extract useful indicators
# ------------------------------------------------------------

log "Creating HTTP finding index..."

INDEX="$WEB_DIR/http_indicators.txt"

{
    echo "============================================================"
    echo "HTTP INDICATORS"
    echo "============================================================"

    grep -Ei \
        'http-title|server:|http-methods|allowed methods|http-security-headers|http-enum|robots|sitemap|authentication|basic|digest|backup|config|error|disclos|interesting|vulnerab|CVE-' \
        "$WEB_DIR/nmap_http.txt" \
        2>/dev/null |
        head -n 1000 || true

} > "$INDEX"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$WEB_DIR/WEB_NMAP_SUMMARY.txt"

{
    echo "============================================================"
    echo "                HTTP NMAP SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo "Ports : $PORTS"
    echo

    echo "HTTP indicators:"
    cat "$INDEX" 2>/dev/null || true

    echo
    echo "IMPORTANT:"
    echo "Nmap NSE output provides enumeration and vulnerability"
    echo "indicators. Validate findings manually before reporting."
    echo
    echo "Collected files:"
    find "$WEB_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "HTTP Nmap assessment completed."
ok "Results saved to: $WEB_DIR"

echo