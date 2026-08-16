#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Web Virtual Host Discovery
#
# Usage:
#   ./web_vhosts.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Discovery only - no exploitation.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

WEB_DIR="$TARGET_DIR/web/05_vhosts"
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
echo "                  WEB VIRTUAL HOST DISCOVERY"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $WEB_DIR"
echo

# ------------------------------------------------------------
# Determine a wordlist
# ------------------------------------------------------------

WORDLIST="${VHOST_WORDLIST:-}"

if [[ -z "$WORDLIST" ]]; then
    for candidate in \
        "/usr/share/seclists/Discovery/DNS/subdomains-top1million-5000.txt" \
        "/usr/share/seclists/Discovery/DNS/namelist.txt" \
        "/usr/share/seclists/Discovery/Web-Content/common.txt"
    do
        if [[ -f "$candidate" ]]; then
            WORDLIST="$candidate"
            break
        fi
    done
fi

if [[ -z "$WORDLIST" ]]; then
    warn "No VHost wordlist found."
    warn "Set VHOST_WORDLIST=/path/to/wordlist before running."
fi

# ------------------------------------------------------------
# Build baseline response
# ------------------------------------------------------------

if command -v curl >/dev/null 2>&1; then

    log "Creating baseline HTTP response..."

    BASELINE="$WEB_DIR/baseline.txt"

    {
        echo "URL: http://$TARGET/"
        curl \
            -k \
            -sS \
            -D - \
            -o /dev/null \
            --max-time 8 \
            "http://$TARGET/" || true

        echo
        echo "URL: https://$TARGET/"
        curl \
            -k \
            -sS \
            -D - \
            -o /dev/null \
            --max-time 8 \
            "https://$TARGET/" || true

    } > "$BASELINE"

    ok "Baseline response saved."

else
    warn "curl is not installed."
fi

# ------------------------------------------------------------
# ffuf Host-header discovery
# ------------------------------------------------------------

if command -v ffuf >/dev/null 2>&1 && [[ -n "$WORDLIST" ]]; then

    log "Running ffuf virtual-host discovery..."

    ffuf \
        -u "http://$TARGET/" \
        -H "Host: FUZZ.$TARGET" \
        -w "$WORDLIST" \
        -ac \
        -t 30 \
        -maxtime 180 \
        -of csv \
        -o "$WEB_DIR/ffuf_vhosts.csv" \
        -s \
        2>/dev/null || true

    ok "ffuf VHost results saved."

else
    warn "ffuf unavailable or no VHost wordlist found."
fi

# ------------------------------------------------------------
# Gobuster VHost discovery fallback
# ------------------------------------------------------------

if command -v gobuster >/dev/null 2>&1 && [[ -n "$WORDLIST" ]]; then

    log "Running gobuster VHost discovery..."

    gobuster vhost \
        -u "http://$TARGET" \
        -w "$WORDLIST" \
        --append-domain \
        -t 20 \
        --timeout 8s \
        > "$WEB_DIR/gobuster_vhosts.txt" \
        2>&1 || true

    ok "Gobuster VHost results saved."

else
    warn "Gobuster unavailable or no VHost wordlist found."
fi

# ------------------------------------------------------------
# Extract candidate hosts
# ------------------------------------------------------------

log "Creating VHost candidate list..."

{
    echo "============================================================"
    echo "VIRTUAL HOST CANDIDATES"
    echo "============================================================"

    grep -Ehi \
        '([[:alnum:]_-]+\.)+[[:alnum:]_-]+|Status:|Words:|Lines:|Size:' \
        "$WEB_DIR"/*.csv "$WEB_DIR"/*.txt \
        2>/dev/null |
        head -n 500 || true

} > "$WEB_DIR/vhost_candidates.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$WEB_DIR/WEB_VHOST_SUMMARY.txt"

{
    echo "============================================================"
    echo "              WEB VIRTUAL HOST SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo
    echo "Wordlist:"
    echo "${WORDLIST:-NOT FOUND}"
    echo
    echo "Candidate VHosts:"
    cat "$WEB_DIR/vhost_candidates.txt" 2>/dev/null || true
    echo
    echo "IMPORTANT:"
    echo "Virtual-host scanner results require manual verification."
    echo "A wordlist match does not automatically prove a separate"
    echo "application exists."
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

ok "Web VHost discovery completed."
ok "Results saved to: $WEB_DIR"

echo