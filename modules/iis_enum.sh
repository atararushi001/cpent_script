#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - IIS Enumeration Module
#
# Usage:
#   ./iis_enum.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Enumeration only - no exploitation.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

IIS_DIR="$TARGET_DIR/19_iis"
mkdir -p "$IIS_DIR"

BLUE='\033[0;34m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

log()  { echo -e "${BLUE}[*]${NC} $1"; }
ok()   { echo -e "${GREEN}[+]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }

echo -e "${CYAN}"
echo "============================================================"
echo "                    IIS ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $IIS_DIR"
echo

# ------------------------------------------------------------
# HTTP / HTTPS service detection
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Identifying web server..."

    nmap \
        -Pn \
        -n \
        -p 80,443,8080,8443 \
        -sV \
        --reason \
        "$TARGET" \
        -oN "$IIS_DIR/web_services.txt" \
        2>&1

    ok "Web service information saved."

else
    warn "Nmap is not installed."
fi

# ------------------------------------------------------------
# HTTP headers
# ------------------------------------------------------------

if command -v curl >/dev/null 2>&1; then

    log "Collecting HTTP headers..."

    {
        for SCHEME in http https; do
            for PORT in 80 443 8080 8443; do

                echo "============================================================"
                echo "$SCHEME://$TARGET:$PORT"
                echo "============================================================"

                if [[ "$PORT" == "80" && "$SCHEME" == "http" ]] ||
                   [[ "$PORT" == "443" && "$SCHEME" == "https" ]] ||
                   [[ "$PORT" == "8080" && "$SCHEME" == "http" ]] ||
                   [[ "$PORT" == "8443" && "$SCHEME" == "https" ]]; then

                    curl \
                        -k \
                        -sS \
                        -I \
                        --max-time 6 \
                        "$SCHEME://$TARGET:$PORT/" || true
                fi

                echo
            done
        done
    } > "$IIS_DIR/http_headers.txt" 2>&1

    ok "HTTP headers saved."

fi

# ------------------------------------------------------------
# IIS-specific Nmap scripts
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Running IIS-specific checks..."

    nmap \
        -Pn \
        -n \
        -p 80,443,8080,8443 \
        --script http-server-header,http-title,http-methods \
        "$TARGET" \
        -oN "$IIS_DIR/nmap_http.txt" \
        2>&1

    ok "HTTP/IIS Nmap results saved."

fi

# ------------------------------------------------------------
# Common IIS files/endpoints - HEAD/GET only
# ------------------------------------------------------------

if command -v curl >/dev/null 2>&1; then

    log "Checking common IIS metadata paths..."

    {
        for PATH_NAME in \
            "/robots.txt" \
            "/sitemap.xml" \
            "/web.config" \
            "/.well-known/security.txt" \
            "/iisstart.htm"

        do
            echo "============================================================"
            echo "PATH: $PATH_NAME"
            echo "============================================================"

            curl \
                -k \
                -sS \
                -i \
                --max-time 6 \
                "http://$TARGET$PATH_NAME" || true

            echo
        done
    } > "$IIS_DIR/common_paths.txt" 2>&1

    ok "Common path checks saved."

fi

# ------------------------------------------------------------
# Extract IIS indicators
# ------------------------------------------------------------

log "Extracting IIS findings..."

{
    echo "============================================================"
    echo "IIS / WEB FINDINGS"
    echo "============================================================"

    grep -RhiE \
        'Microsoft-IIS|IIS/|ASP\.NET|ASP\.NET Core|Server:|X-Powered-By|web\.config|iisstart|TRACE|OPTIONS|PUT|DELETE' \
        "$IIS_DIR"/*.txt \
        2>/dev/null |
        head -n 200 || true

} > "$IIS_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$IIS_DIR/IIS_SUMMARY.txt"

{
    echo "============================================================"
    echo "                    IIS ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Server/version indicators:"
    grep -RhiE \
        'Microsoft-IIS|IIS/[0-9]|ASP\.NET|X-Powered-By' \
        "$IIS_DIR"/*.txt \
        2>/dev/null |
        head -n 50 || true

    echo
    echo "HTTP methods:"
    grep -RhiE \
        'Allowed methods|Methods:|TRACE|OPTIONS|PUT|DELETE' \
        "$IIS_DIR"/*.txt \
        2>/dev/null |
        head -n 50 || true

    echo
    echo "Common metadata paths:"
    grep -E \
        '^HTTP/[0-9.]+ ' \
        "$IIS_DIR/common_paths.txt" \
        2>/dev/null || true

    echo
    echo "Collected files:"
    find "$IIS_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "IIS enumeration completed."
ok "Results saved to: $IIS_DIR"

echo