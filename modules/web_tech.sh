#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Web Technology Fingerprinting Module
#
# Usage:
#   ./web_tech.sh <TARGET> <TARGET_DIRECTORY>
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

TECH_DIR="$TARGET_DIR/38_web_tech"
mkdir -p "$TECH_DIR"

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
echo "                WEB TECHNOLOGY FINGERPRINTING"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $TECH_DIR"
echo

# ------------------------------------------------------------
# Select reachable web schemes/ports
# ------------------------------------------------------------

URLS=(
    "http://$TARGET/"
    "https://$TARGET/"
    "http://$TARGET:8000/"
    "http://$TARGET:8080/"
    "http://$TARGET:8081/"
    "http://$TARGET:8088/"
    "https://$TARGET:8443/"
    "http://$TARGET:8888/"
)

# ------------------------------------------------------------
# HTTP response/header collection
# ------------------------------------------------------------

if command -v curl >/dev/null 2>&1; then

    log "Collecting web responses and technology indicators..."

    {
        for URL in "${URLS[@]}"; do

            echo "============================================================"
            echo "$URL"
            echo "============================================================"

            curl \
                -k \
                -sS \
                -D - \
                -L \
                --max-time 8 \
                -o /tmp/cpent_web_body_$$ \
                "$URL" || true

            echo
            echo "----- BODY TECHNOLOGY MARKERS -----"

            if [[ -f /tmp/cpent_web_body_$$ ]]; then
                grep -Eio \
                    'WordPress|Drupal|Joomla|Laravel|Django|Flask|Rails|Next\.js|Nuxt|React|Angular|Vue|jQuery|Bootstrap|PHP|ASP\.NET|Express|Node\.js|Tomcat|Spring|Struts|Grafana|Jenkins|GitLab' \
                    /tmp/cpent_web_body_$$ |
                    sort -fu |
                    head -n 100 || true
            fi

            rm -f /tmp/cpent_web_body_$$
            echo

        done
    } > "$TECH_DIR/http_fingerprint.txt" 2>&1

    ok "HTTP fingerprint information saved."

else
    warn "curl is not installed."
fi

# ------------------------------------------------------------
# WhatWeb if available
# ------------------------------------------------------------

if command -v whatweb >/dev/null 2>&1; then

    log "Running WhatWeb..."

    whatweb \
        --no-errors \
        --color=never \
        --log-verbose="$TECH_DIR/whatweb.txt" \
        "http://$TARGET/" \
        "https://$TARGET/" \
        2>&1 || true

    ok "WhatWeb results saved."

else
    warn "WhatWeb is not installed - using curl/Nmap fingerprinting."
fi

# ------------------------------------------------------------
# Nmap HTTP fingerprinting
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Collecting Nmap web fingerprints..."

    nmap \
        -Pn \
        -n \
        -p 80,443,8000,8080,8081,8088,8443,8888 \
        -sV \
        --script http-title,http-server-header \
        "$TARGET" \
        -oN "$TECH_DIR/nmap_web_tech.txt" \
        2>&1

    ok "Nmap web fingerprint saved."

fi

# ------------------------------------------------------------
# Extract technology indicators
# ------------------------------------------------------------

log "Extracting technology findings..."

{
    echo "============================================================"
    echo "WEB TECHNOLOGY FINDINGS"
    echo "============================================================"

    grep -RhiE \
        'WordPress|Drupal|Joomla|Laravel|Django|Flask|Rails|Next\.js|Nuxt|React|Angular|Vue|jQuery|Bootstrap|PHP|ASP\.NET|Express|Node\.js|Tomcat|Spring|Struts|Grafana|Jenkins|GitLab|Apache|nginx|Microsoft-IIS' \
        "$TECH_DIR"/*.txt \
        2>/dev/null |
        sort -fu |
        head -n 250 || true

} > "$TECH_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$TECH_DIR/WEB_TECH_SUMMARY.txt"

{
    echo "============================================================"
    echo "             WEB TECHNOLOGY FINGERPRINT SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo
    echo "Technology indicators are reconnaissance leads and should"
    echo "be manually verified before treating them as confirmed."
    echo

    echo "Detected indicators:"
    cat "$TECH_DIR/interesting_findings.txt" 2>/dev/null || true

    echo
    echo "Server/header indicators:"
    grep -RhiE \
        'Server:|X-Powered-By:|Set-Cookie:|Location:' \
        "$TECH_DIR"/*.txt \
        2>/dev/null |
        head -n 100 || true

    echo
    echo "Collected files:"
    find "$TECH_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "Web technology fingerprinting completed."
ok "Results saved to: $TECH_DIR"

echo