#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Web Directory / File Enumeration
#
# Usage:
#   ./web_dirs.sh <TARGET> <TARGET_DIRECTORY>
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

WEB_DIR="$TARGET_DIR/web/03_directories"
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
echo "              WEB DIRECTORY / FILE ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $WEB_DIR"
echo

URLS="$TARGET_DIR/web/01_discovery/url_candidates.txt"

if [[ ! -s "$URLS" ]]; then
    URLS="$WEB_DIR/url_candidates.txt"

    cat > "$URLS" <<EOF
http://$TARGET/
https://$TARGET/
http://$TARGET:8000/
http://$TARGET:8080/
https://$TARGET:8443/
EOF

    warn "No discovery URL list found; using common web endpoints."
fi

# ------------------------------------------------------------
# Select a wordlist
# ------------------------------------------------------------

WORDLIST=""

for candidate in \
    "/usr/share/seclists/Discovery/Web-Content/raft-medium-directories.txt" \
    "/usr/share/seclists/Discovery/Web-Content/common.txt" \
    "/usr/share/wordlists/dirb/common.txt" \
    "/usr/share/dirb/wordlists/common.txt"
do
    if [[ -f "$candidate" ]]; then
        WORDLIST="$candidate"
        break
    fi
done

if [[ -z "$WORDLIST" ]]; then
    warn "No standard web wordlist found."
    warn "Install SecLists or provide a wordlist via WEB_WORDLIST."
    WORDLIST="${WEB_WORDLIST:-}"
else
    log "Using wordlist: $WORDLIST"
fi

# ------------------------------------------------------------
# ffuf
# ------------------------------------------------------------

if command -v ffuf >/dev/null 2>&1 && [[ -n "$WORDLIST" ]]; then

    log "Running ffuf directory enumeration..."

    : > "$WEB_DIR/ffuf.txt"

    while IFS= read -r URL; do
        [[ -z "$URL" ]] && continue

        BASE="${URL%/}"

        echo "============================================================" >> "$WEB_DIR/ffuf.txt"
        echo "URL: $BASE" >> "$WEB_DIR/ffuf.txt"
        echo "============================================================" >> "$WEB_DIR/ffuf.txt"

        ffuf \
            -u "$BASE/FUZZ" \
            -w "$WORDLIST" \
            -ac \
            -t 30 \
            -maxtime 120 \
            -of csv \
            -o /tmp/cpent_ffuf_$$.csv \
            -s \
            2>/dev/null || true

        if [[ -f /tmp/cpent_ffuf_$$.csv ]]; then
            cat /tmp/cpent_ffuf_$$.csv >> "$WEB_DIR/ffuf.txt"
            rm -f /tmp/cpent_ffuf_$$.csv
        fi

        echo >> "$WEB_DIR/ffuf.txt"

    done < "$URLS"

    ok "ffuf results saved."

else
    warn "ffuf not available or no wordlist found."
fi

# ------------------------------------------------------------
# Feroxbuster fallback
# ------------------------------------------------------------

if command -v feroxbuster >/dev/null 2>&1 && [[ -n "$WORDLIST" ]]; then

    log "Running feroxbuster directory enumeration..."

    : > "$WEB_DIR/feroxbuster.txt"

    while IFS= read -r URL; do
        [[ -z "$URL" ]] && continue

        echo "============================================================" >> "$WEB_DIR/feroxbuster.txt"
        echo "URL: $URL" >> "$WEB_DIR/feroxbuster.txt"
        echo "============================================================" >> "$WEB_DIR/feroxbuster.txt"

        feroxbuster \
            -u "$URL" \
            -w "$WORDLIST" \
            -t 20 \
            --no-state \
            --silent \
            --timeout 8 \
            >> "$WEB_DIR/feroxbuster.txt" 2>&1 || true

        echo >> "$WEB_DIR/feroxbuster.txt"

    done < "$URLS"

    ok "Feroxbuster results saved."

else
    warn "Feroxbuster not available or no wordlist found."
fi

# ------------------------------------------------------------
# Gobuster fallback
# ------------------------------------------------------------

if command -v gobuster >/dev/null 2>&1 && [[ -n "$WORDLIST" ]]; then

    log "Running gobuster directory enumeration..."

    : > "$WEB_DIR/gobuster.txt"

    while IFS= read -r URL; do
        [[ -z "$URL" ]] && continue

        echo "============================================================" >> "$WEB_DIR/gobuster.txt"
        echo "URL: $URL" >> "$WEB_DIR/gobuster.txt"
        echo "============================================================" >> "$WEB_DIR/gobuster.txt"

        gobuster dir \
            -u "$URL" \
            -w "$WORDLIST" \
            -q \
            -t 20 \
            --timeout 8s \
            >> "$WEB_DIR/gobuster.txt" 2>&1 || true

        echo >> "$WEB_DIR/gobuster.txt"

    done < "$URLS"

    ok "Gobuster results saved."

else
    warn "Gobuster not available or no wordlist found."
fi

# ------------------------------------------------------------
# Interesting file/route extraction
# ------------------------------------------------------------

log "Extracting interesting web paths..."

{
    echo "============================================================"
    echo "INTERESTING WEB PATHS"
    echo "============================================================"

    grep -RhiE \
        '/(admin|administrator|login|signin|dashboard|api|api/v[0-9]+|swagger|openapi|graphql|debug|test|dev|backup|backups|uploads?|files?|config|\.git|\.env|server-status|phpinfo|robots\.txt|sitemap\.xml)(/|$|[[:space:]])|\.bak([[:space:]]|$)|\.old([[:space:]]|$)|\.zip([[:space:]]|$)|\.tar([[:space:]]|$)|\.gz([[:space:]]|$)|\.sql([[:space:]]|$)' \
        "$WEB_DIR"/*.txt \
        2>/dev/null |
        head -n 500 || true

} > "$WEB_DIR/interesting_paths.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$WEB_DIR/WEB_DIRS_SUMMARY.txt"

{
    echo "============================================================"
    echo "           WEB DIRECTORY / FILE ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Potentially interesting paths:"
    cat "$WEB_DIR/interesting_paths.txt" 2>/dev/null || true

    echo
    echo "HTTP status/path indicators:"
    grep -RhiE \
        'Status:|[[:space:]]200[[:space:]]|[[:space:]]301[[:space:]]|[[:space:]]302[[:space:]]|[[:space:]]401[[:space:]]|[[:space:]]403[[:space:]]|[[:space:]]500[[:space:]]' \
        "$WEB_DIR"/*.txt \
        2>/dev/null |
        head -n 300 || true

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

ok "Web directory/file enumeration completed."
ok "Results saved to: $WEB_DIR"

echo