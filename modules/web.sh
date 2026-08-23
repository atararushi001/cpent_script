#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Web Enumeration Module
# Usage:
#   ./web.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Enumeration only - no exploitation.
# ============================================================

set -u

TARGET="${1:-}"
TARGET_DIR="${2:-}"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

WEB_DIR="$TARGET_DIR/03_web"

mkdir -p "$WEB_DIR"

log() {
    echo -e "${BLUE}[*]${NC} $1"
}

ok() {
    echo -e "${GREEN}[+]${NC} $1"
}

warn() {
    echo -e "${YELLOW}[!]${NC} $1"
}

exists() {
    command -v "$1" >/dev/null 2>&1
}

echo -e "${CYAN}"
echo "============================================================"
echo "                    WEB ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $WEB_DIR"
echo

# ------------------------------------------------------------
# Determine HTTP/HTTPS targets dynamically across ALL open ports
# ------------------------------------------------------------

URLS=()

# Gather candidate ports: 80, 443 + any open port detected in Nmap
CANDIDATE_PORTS=("80" "443" "8000" "8008" "8080" "8081" "8443" "8888" "3000" "5000" "9000" "9090" "10000")
if [[ -f "$TARGET_DIR/02_nmap/open_tcp_ports.txt" ]]; then
    IFS=',' read -ra DISCOVERED <<< "$(cat "$TARGET_DIR/02_nmap/open_tcp_ports.txt" 2>/dev/null | tr -d ' \t\r\n')"
    for p in "${DISCOVERED[@]}"; do
        [[ -n "$p" ]] && CANDIDATE_PORTS+=("$p")
    done
fi

# De-duplicate candidate ports
UNIQUE_PORTS=($(printf "%s\n" "${CANDIDATE_PORTS[@]}" | sort -n -u))

if exists curl; then
    log "Probing web services across candidate open ports: ${UNIQUE_PORTS[*]}..."

    for PORT in "${UNIQUE_PORTS[@]}"; do
        # curl reports http_code=000 when it never got a parseable HTTP
        # response (closed port, connection refused, or a non-HTTP
        # service - e.g. FTP/SSH - sending back a banner curl can't
        # parse as HTTP). "000" is still 3 digits, so a naive
        # ^[0-9]{3}$ match treats every one of those failures as a hit.
        # Real HTTP status codes are always 1xx-5xx, so anchor on that.
        # Test HTTP
        if curl -sS --max-time 4 -o /dev/null -w "%{http_code}" "http://${TARGET}:${PORT}" 2>/dev/null | grep -qE '^[1-5][0-9]{2}$'; then
            URLS+=("http://${TARGET}:${PORT}")
            ok "HTTP detected on port $PORT"
        # Test HTTPS
        elif curl -k -sS --max-time 4 -o /dev/null -w "%{http_code}" "https://${TARGET}:${PORT}" 2>/dev/null | grep -qE '^[1-5][0-9]{2}$'; then
            URLS+=("https://${TARGET}:${PORT}")
            ok "HTTPS detected on port $PORT"
        fi
    done
fi

if [[ ${#URLS[@]} -eq 0 ]]; then
    warn "No HTTP/HTTPS service detected on target ports."
    exit 0
fi

# ------------------------------------------------------------
# Process each URL
# ------------------------------------------------------------

for URL in "${URLS[@]}"; do

    # Convert URL into a safe filename.
    SAFE_NAME=$(echo "$URL" | sed 's#https\?://##; s#[/:]#_#g')

    echo
    echo "------------------------------------------------------------"
    echo "Target URL: $URL"
    echo "------------------------------------------------------------"

    # --------------------------------------------------------
    # HTTP headers
    # --------------------------------------------------------

    log "Collecting HTTP headers..."

    curl -k -sS -I \
        --max-time 15 \
        "$URL" \
        > "$WEB_DIR/${SAFE_NAME}_headers.txt" 2>&1

    ok "Headers saved."

    # --------------------------------------------------------
    # Final URL / redirect information
    # --------------------------------------------------------

    log "Checking redirects..."

    curl -k -sS \
        -L \
        -o /dev/null \
        -w "URL: %{url_effective}\nHTTP: %{http_code}\nContent-Type: %{content_type}\nRedirect: %{redirect_url}\n" \
        --max-time 15 \
        "$URL" \
        > "$WEB_DIR/${SAFE_NAME}_response_info.txt" 2>&1

    # --------------------------------------------------------
    # robots.txt
    # --------------------------------------------------------

    log "Checking robots.txt..."

    curl -k -sS \
        --max-time 10 \
        "$URL/robots.txt" \
        > "$WEB_DIR/${SAFE_NAME}_robots.txt" 2>&1

    # --------------------------------------------------------
    # sitemap.xml
    # --------------------------------------------------------

    log "Checking sitemap.xml..."

    curl -k -sS \
        --max-time 10 \
        "$URL/sitemap.xml" \
        > "$WEB_DIR/${SAFE_NAME}_sitemap.xml" 2>&1

    # --------------------------------------------------------
    # Common security files
    # --------------------------------------------------------

    log "Checking common files..."

    {
        echo "===== security.txt ====="
        curl -k -sS --max-time 10 "$URL/.well-known/security.txt"

        echo
        echo "===== humans.txt ====="
        curl -k -sS --max-time 10 "$URL/humans.txt"

        echo
        echo "===== crossdomain.xml ====="
        curl -k -sS --max-time 10 "$URL/crossdomain.xml"

        echo
        echo "===== clientaccesspolicy.xml ====="
        curl -k -sS --max-time 10 "$URL/clientaccesspolicy.xml"

    } > "$WEB_DIR/${SAFE_NAME}_common_files.txt" 2>&1

    # --------------------------------------------------------
    # WhatWeb
    # --------------------------------------------------------

    if exists whatweb; then

        log "Running WhatWeb..."

        whatweb \
            --color=never \
            "$URL" \
            > "$WEB_DIR/${SAFE_NAME}_whatweb.txt" 2>&1

        ok "WhatWeb results saved."

    else
        warn "WhatWeb not installed - skipping."
    fi

    # --------------------------------------------------------
    # Nikto
    # --------------------------------------------------------

    if exists nikto; then

        log "Running Nikto..."

        nikto \
            -host "$URL" \
            -nointeractive \
            > "$WEB_DIR/${SAFE_NAME}_nikto.txt" 2>&1

        ok "Nikto results saved."

    else
        warn "Nikto not installed - skipping."
    fi

    # --------------------------------------------------------
    # Gobuster
    # --------------------------------------------------------

    WORDLIST=""

    for candidate in \
        "/usr/share/seclists/Discovery/Web-Content/directory-list-2.3-medium.txt" \
        "/usr/share/seclists/Discovery/Web-Content/common.txt" \
        "/usr/share/wordlists/dirb/common.txt"
    do
        if [[ -f "$candidate" ]]; then
            WORDLIST="$candidate"
            break
        fi
    done

    if exists gobuster && [[ -n "$WORDLIST" ]]; then

        log "Running Gobuster..."

        gobuster dir \
            -u "$URL" \
            -w "$WORDLIST" \
            -t 20 \
            --no-error \
            -o "$WEB_DIR/${SAFE_NAME}_gobuster.txt" \
            2>&1

        ok "Gobuster results saved."

    elif ! exists gobuster; then

        warn "Gobuster not installed - skipping."

    else

        warn "No suitable Gobuster wordlist found - skipping."

    fi

    # --------------------------------------------------------
    # FFUF
    # --------------------------------------------------------

    if exists ffuf && [[ -n "$WORDLIST" ]]; then

        log "Running FFUF..."

        # ffuf has no "-of text" format (valid: json/ejson/html/md/csv/
        # ecsv/all) - passing it made every call fail outright and dump
        # the help text instead of scanning. -s (silent, matches only)
        # plus a plain stdout redirect gives the plain-text match list
        # that was actually intended here, with no -o/-of needed.
        ffuf \
            -u "$URL/FUZZ" \
            -w "$WORDLIST" \
            -t 20 \
            -mc 200,204,301,302,307,401,403 \
            -s \
            > "$WEB_DIR/${SAFE_NAME}_ffuf.txt" 2>&1

        ok "FFUF results saved."

    elif ! exists ffuf; then

        warn "FFUF not installed - skipping."

    fi

done

# ------------------------------------------------------------
# Create web summary
# ------------------------------------------------------------

SUMMARY="$WEB_DIR/WEB_SUMMARY.txt"

{
    echo "============================================================"
    echo "                    WEB ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Detected URLs:"
    printf '%s\n' "${URLS[@]}"

    echo
    echo "Collected files:"
    find "$WEB_DIR" -maxdepth 1 -type f \
        -printf '%f\n' 2>/dev/null | sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "Web enumeration completed."
ok "Results saved to: $WEB_DIR"

echo