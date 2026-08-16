#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Web TLS / SSL Configuration Assessment
#
# Usage:
#   ./web_tls.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Read-only TLS/certificate assessment - no exploitation.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

WEB_DIR="$TARGET_DIR/web/13_tls"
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
echo "                 WEB TLS / SSL ASSESSMENT"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $WEB_DIR"
echo

URLS="$TARGET_DIR/web/01_discovery/url_candidates.txt"

if [[ ! -s "$URLS" ]]; then
    URLS="$WEB_DIR/url_candidates.txt"
    cat > "$URLS" <<EOF
https://$TARGET/
https://$TARGET:443/
https://$TARGET:8443/
EOF
    warn "No discovery URL list found; using common HTTPS URLs."
fi

# ------------------------------------------------------------
# OpenSSL certificate and handshake inspection
# ------------------------------------------------------------

if command -v openssl >/dev/null 2>&1; then

    log "Inspecting TLS certificates and handshakes..."

    OPENSSL_OUT="$WEB_DIR/openssl.txt"
    : > "$OPENSSL_OUT"

    while IFS= read -r URL; do
        [[ -z "$URL" ]] && continue
        [[ "$URL" != https://* ]] && continue

        HOSTPORT="${URL#https://}"
        HOSTPORT="${HOSTPORT%%/*}"

        HOST="${HOSTPORT%%:*}"
        PORT="${HOSTPORT#*:}"

        if [[ "$PORT" == "$HOSTPORT" ]]; then
            PORT=443
        fi

        {
            echo "============================================================"
            echo "Endpoint: $HOST:$PORT"
            echo "============================================================"

            timeout 10 openssl s_client \
                -connect "$HOST:$PORT" \
                -servername "$HOST" \
                -showcerts \
                </dev/null 2>&1 |
            grep -Ei \
                'Protocol|Cipher|Verify return|subject=|issuer=|Not Before|Not After|DNS:|error|alert' |
            head -n 100 || true

            echo

        } >> "$OPENSSL_OUT"

    done < "$URLS"

    ok "OpenSSL TLS results saved."

else
    warn "openssl is not installed."
fi

# ------------------------------------------------------------
# Nmap TLS enumeration
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Running Nmap TLS enumeration..."

    nmap \
        -Pn \
        -n \
        -p 443,8443,9443 \
        -sV \
        --script ssl-cert,ssl-enum-ciphers \
        "$TARGET" \
        -oN "$WEB_DIR/nmap_tls.txt" \
        2>&1 || true

    ok "Nmap TLS results saved."

else
    warn "nmap is not installed."
fi

# ------------------------------------------------------------
# testssl.sh if installed
# ------------------------------------------------------------

if command -v testssl.sh >/dev/null 2>&1; then

    log "Running testssl.sh..."

    : > "$WEB_DIR/testssl.txt"

    while IFS= read -r URL; do
        [[ -z "$URL" ]] && continue
        [[ "$URL" != https://* ]] && continue

        {
            echo "============================================================"
            echo "URL: $URL"
            echo "============================================================"

            testssl.sh \
                --quiet \
                --warnings batch \
                "$URL" 2>&1 || true

            echo

        } >> "$WEB_DIR/testssl.txt"

    done < "$URLS"

    ok "testssl.sh results saved."

else
    warn "testssl.sh is not installed; using OpenSSL/Nmap where available."
fi

# ------------------------------------------------------------
# Extract certificate information
# ------------------------------------------------------------

CERT_INFO="$WEB_DIR/certificate_indicators.txt"

{
    echo "============================================================"
    echo "CERTIFICATE INDICATORS"
    echo "============================================================"

    grep -Ei \
        'subject=|issuer=|Not Before|Not After|DNS:|Verify return|expired|self[- ]signed|mismatch|weak|error' \
        "$WEB_DIR"/*.txt \
        2>/dev/null |
        head -n 500 || true

} > "$CERT_INFO"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$WEB_DIR/WEB_TLS_SUMMARY.txt"

{
    echo "============================================================"
    echo "                 WEB TLS / SSL SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Certificate indicators:"
    cat "$CERT_INFO"

    echo
    echo "Potential TLS findings from Nmap/testssl:"
    grep -Ei \
        'SSLv2|SSLv3|TLSv1\.0|TLSv1\.1|weak|insecure|expired|self-signed|RC4|3DES|DES|NULL|EXPORT|anonymous|MD5|SHA1|vulnerable' \
        "$WEB_DIR"/*.txt \
        2>/dev/null |
        head -n 300 || true

    echo
    echo "IMPORTANT:"
    echo "TLS scanner output is evidence for review, not automatic proof"
    echo "of exploitability. Confirm the endpoint, protocol, cipher, and"
    echo "certificate context before reporting a finding."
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

ok "Web TLS assessment completed."
ok "Results saved to: $WEB_DIR"

echo