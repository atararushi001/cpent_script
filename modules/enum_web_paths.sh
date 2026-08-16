#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Web Path Enumeration Module
#
# Usage:
#   ./enum_web_paths.sh <TARGET> <TARGET_DIRECTORY>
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

WEB_DIR="$TARGET_DIR/21_web_paths"
mkdir -p "$WEB_DIR"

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
echo "                  WEB PATH ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $WEB_DIR"
echo

# ------------------------------------------------------------
# Select URL
# ------------------------------------------------------------

URL="https://$TARGET"

if command -v curl >/dev/null 2>&1; then

    if ! curl -k -sS --max-time 5 -o /dev/null "$URL/"; then
        URL="http://$TARGET"
    fi

else
    warn "curl is not installed."
    exit 1
fi

echo "Base URL: $URL"
echo

# ------------------------------------------------------------
# Wordlist selection
# ------------------------------------------------------------

WORDLIST=""

for candidate in \
    /usr/share/seclists/Discovery/Web-Content/common.txt \
    /usr/share/wordlists/dirb/common.txt \
    /usr/share/seclists/Discovery/Web-Content/quickhits.txt
do
    if [[ -f "$candidate" ]]; then
        WORDLIST="$candidate"
        break
    fi
done

# ------------------------------------------------------------
# ffuf enumeration
# ------------------------------------------------------------

if command -v ffuf >/dev/null 2>&1 && [[ -n "$WORDLIST" ]]; then

    log "Running ffuf content discovery..."

    ffuf \
        -u "$URL/FUZZ" \
        -w "$WORDLIST" \
        -mc 200,204,301,302,307,308,401,403 \
        -fc 404 \
        -t 20 \
        -rate 100 \
        -timeout 5 \
        -noninteractive \
        -of json \
        -o "$WEB_DIR/ffuf.json" \
        2>&1 |
        tee "$WEB_DIR/ffuf.log"

    ok "ffuf results saved."

elif command -v gobuster >/dev/null 2>&1 && [[ -n "$WORDLIST" ]]; then

    log "ffuf unavailable; using gobuster..."

    gobuster dir \
        -u "$URL" \
        -w "$WORDLIST" \
        -t 20 \
        --timeout 5s \
        -o "$WEB_DIR/gobuster.txt" \
        2>&1

    ok "Gobuster results saved."

else

    warn "Neither ffuf nor gobuster with a usable wordlist is available."

fi

# ------------------------------------------------------------
# Common sensitive/interesting paths
# ------------------------------------------------------------

log "Checking a small set of common metadata paths..."

{
    for PATH_NAME in \
        "/robots.txt" \
        "/sitemap.xml" \
        "/.well-known/security.txt" \
        "/favicon.ico" \
        "/server-status" \
        "/server-info" \
        "/status" \
        "/health" \
        "/api" \
        "/api/" \
        "/docs" \
        "/swagger" \
        "/swagger/" \
        "/swagger.json" \
        "/openapi.json"

    do

        CODE="$(
            curl \
                -k \
                -sS \
                -o /dev/null \
                -w '%{http_code}' \
                --max-time 5 \
                "$URL$PATH_NAME" \
                2>/dev/null
        )"

        SIZE="$(
            curl \
                -k \
                -sS \
                -o /dev/null \
                -w '%{size_download}' \
                --max-time 5 \
                "$URL$PATH_NAME" \
                2>/dev/null
        )"

        printf "%-35s HTTP %-3s size=%s\n" \
            "$PATH_NAME" "$CODE" "$SIZE"

    done

} > "$WEB_DIR/common_paths.txt"

ok "Common path checks saved."

# ------------------------------------------------------------
# Extract redirects/statuses from ffuf/gobuster
# ------------------------------------------------------------

log "Generating concise path list..."

{
    echo "============================================================"
    echo "DISCOVERED WEB PATHS"
    echo "============================================================"

    if [[ -f "$WEB_DIR/gobuster.txt" ]]; then
        grep -E \
            'Status: [0-9]{3}|^/[^ ]+' \
            "$WEB_DIR/gobuster.txt" \
            2>/dev/null |
            head -n 200 || true
    fi

    if [[ -f "$WEB_DIR/ffuf.json" ]]; then
        if command -v jq >/dev/null 2>&1; then
            jq -r \
                '.results[] | "\(.status)\t\(.length)\t\(.url)"' \
                "$WEB_DIR/ffuf.json" \
                2>/dev/null |
                sort -k1,1n -k3,3 |
                head -n 300 || true
        else
            echo "jq not installed; inspect ffuf.json directly."
        fi
    fi

} > "$WEB_DIR/discovered_paths.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$WEB_DIR/WEB_PATHS_SUMMARY.txt"

{
    echo "============================================================"
    echo "               WEB PATH ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target : $TARGET"
    echo "Base URL: $URL"
    echo "Date   : $(date)"
    echo

    echo "Wordlist:"
    echo "${WORDLIST:-Not found}"

    echo
    echo "Common path responses:"
    cat "$WEB_DIR/common_paths.txt" 2>/dev/null || true

    echo
    echo "Discovered paths:"
    if [[ -s "$WEB_DIR/discovered_paths.txt" ]]; then
        cat "$WEB_DIR/discovered_paths.txt"
    else
        echo "No path-discovery results."
    fi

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

ok "Web path enumeration completed."
ok "Results saved to: $WEB_DIR"

echo