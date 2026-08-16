#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Generic HTTP Enumeration Module
#
# Usage:
#   ./http_enum.sh <TARGET> <TARGET_DIRECTORY>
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

HTTP_DIR="$TARGET_DIR/20_http"
mkdir -p "$HTTP_DIR"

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
echo "                  GENERIC HTTP ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $HTTP_DIR"
echo

# ------------------------------------------------------------
# Nmap HTTP detection
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Collecting HTTP service information..."

    nmap \
        -Pn \
        -n \
        -p 80,443,8000,8008,8080,8081,8088,8443,8888 \
        -sV \
        --script http-title,http-server-header,http-methods \
        "$TARGET" \
        -oN "$HTTP_DIR/nmap_http.txt" \
        2>&1

    ok "Nmap HTTP information saved."

else
    warn "Nmap is not installed."
fi

# ------------------------------------------------------------
# HTTP headers and title
# ------------------------------------------------------------

if command -v curl >/dev/null 2>&1; then

    log "Collecting HTTP headers..."

    {
        declare -A URLS=(
            ["http80"]="http://$TARGET/"
            ["https443"]="https://$TARGET/"
            ["http8000"]="http://$TARGET:8000/"
            ["http8008"]="http://$TARGET:8008/"
            ["http8080"]="http://$TARGET:8080/"
            ["http8081"]="http://$TARGET:8081/"
            ["http8088"]="http://$TARGET:8088/"
            ["https8443"]="https://$TARGET:8443/"
            ["http8888"]="http://$TARGET:8888/"
        )

        for NAME in "${!URLS[@]}"; do

            URL="${URLS[$NAME]}"

            echo "============================================================"
            echo "$URL"
            echo "============================================================"

            curl \
                -k \
                -sS \
                -I \
                --max-time 6 \
                "$URL" || true

            echo

        done

    } > "$HTTP_DIR/headers.txt" 2>&1

    ok "HTTP headers saved."

else
    warn "curl is not installed."
fi

# ------------------------------------------------------------
# robots.txt and sitemap.xml
# ------------------------------------------------------------

if command -v curl >/dev/null 2>&1; then

    log "Checking common metadata files..."

    {
        for URL in \
            "http://$TARGET/robots.txt" \
            "https://$TARGET/robots.txt" \
            "http://$TARGET/sitemap.xml" \
            "https://$TARGET/sitemap.xml" \
            "http://$TARGET/.well-known/security.txt" \
            "https://$TARGET/.well-known/security.txt"

        do

            echo "============================================================"
            echo "$URL"
            echo "============================================================"

            curl \
                -k \
                -sS \
                --max-time 6 \
                "$URL" || true

            echo

        done

    } > "$HTTP_DIR/metadata.txt" 2>&1

    ok "HTTP metadata saved."

fi

# ------------------------------------------------------------
# Security headers
# ------------------------------------------------------------

if command -v curl >/dev/null 2>&1; then

    log "Checking common security headers..."

    {
        curl \
            -k \
            -sS \
            -I \
            --max-time 8 \
            "https://$TARGET/" 2>/dev/null |
            grep -Ei \
                'Strict-Transport-Security|Content-Security-Policy|X-Frame-Options|X-Content-Type-Options|Referrer-Policy|Permissions-Policy|Cross-Origin' \
            || true

    } > "$HTTP_DIR/security_headers.txt"

    ok "Security-header results saved."

fi

# ------------------------------------------------------------
# OPTIONS
# ------------------------------------------------------------

if command -v curl >/dev/null 2>&1; then

    log "Checking HTTP OPTIONS..."

    {
        curl \
            -k \
            -sS \
            -X OPTIONS \
            -i \
            --max-time 8 \
            "https://$TARGET/" || true

        echo

        curl \
            -sS \
            -X OPTIONS \
            -i \
            --max-time 8 \
            "http://$TARGET/" || true

    } > "$HTTP_DIR/options.txt" 2>&1

    ok "OPTIONS results saved."

fi

# ------------------------------------------------------------
# Extract technologies / interesting indicators
# ------------------------------------------------------------

log "Extracting HTTP findings..."

{
    echo "============================================================"
    echo "HTTP FINDINGS"
    echo "============================================================"

    grep -RhiE \
        'Server:|X-Powered-By:|Set-Cookie:|Location:|Content-Security-Policy:|Strict-Transport-Security:|X-Frame-Options:|X-Content-Type-Options:|Allow:|Microsoft-IIS|Apache|nginx|PHP|ASP\.NET|Express|Tomcat|Jetty|Django|Flask' \
        "$HTTP_DIR"/*.txt \
        2>/dev/null |
        head -n 250 || true

} > "$HTTP_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$HTTP_DIR/HTTP_SUMMARY.txt"

{
    echo "============================================================"
    echo "                  HTTP ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Server indicators:"
    grep -RhiE \
        'Server:|X-Powered-By:|Microsoft-IIS|Apache|nginx|PHP|ASP\.NET|Express|Tomcat|Jetty' \
        "$HTTP_DIR"/*.txt \
        2>/dev/null |
        head -n 80 || true

    echo
    echo "Security headers:"
    if [[ -s "$HTTP_DIR/security_headers.txt" ]]; then
        cat "$HTTP_DIR/security_headers.txt"
    else
        echo "No security-header data collected."
    fi

    echo
    echo "Allowed methods:"
    grep -RhiE \
        '^Allow:|Allowed methods|Methods:' \
        "$HTTP_DIR"/*.txt \
        2>/dev/null |
        head -n 50 || true

    echo
    echo "Collected files:"
    find "$HTTP_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "HTTP enumeration completed."
ok "Results saved to: $HTTP_DIR"

echo