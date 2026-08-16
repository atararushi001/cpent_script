#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - TLS/SSL Enumeration Module
#
# Usage:
#   ./tls_enum.sh <TARGET> <TARGET_DIRECTORY>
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

TLS_DIR="$TARGET_DIR/37_tls"
mkdir -p "$TLS_DIR"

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
echo "                    TLS/SSL ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $TLS_DIR"
echo

# ------------------------------------------------------------
# Nmap TLS enumeration
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Enumerating TLS-enabled services..."

    nmap \
        -Pn \
        -n \
        -p 443,465,636,8443,993,995,5986 \
        -sV \
        --script ssl-enum-ciphers,ssl-cert \
        "$TARGET" \
        -oN "$TLS_DIR/nmap_tls.txt" \
        2>&1

    ok "Nmap TLS results saved."

else
    warn "Nmap is not installed."
fi

# ------------------------------------------------------------
# OpenSSL certificate collection
# ------------------------------------------------------------

if command -v openssl >/dev/null 2>&1; then

    log "Collecting TLS certificates..."

    {
        for PORT in 443 465 636 8443 993 995 5986; do

            echo "============================================================"
            echo "PORT: $PORT"
            echo "============================================================"

            timeout 10 openssl s_client \
                -connect "$TARGET:$PORT" \
                -servername "$TARGET" \
                -showcerts \
                </dev/null 2>&1 |
                sed -n '/Certificate chain/,$p' |
                head -n 120 || true

            echo

        done
    } > "$TLS_DIR/certificates.txt"

    ok "TLS certificate information saved."

else
    warn "openssl is not installed."
fi

# ------------------------------------------------------------
# Extract certificate names and weak protocol/cipher indicators
# ------------------------------------------------------------

log "Extracting TLS findings..."

{
    echo "============================================================"
    echo "TLS FINDINGS"
    echo "============================================================"

    grep -RhiE \
        'TLSv1\.0|TLSv1\.1|TLSv1\.2|TLSv1\.3|SSLv2|SSLv3|RC4|3DES|DES|NULL|EXPORT|MD5|SHA1|weak|certificate|Subject:|Issuer:|Not valid|expired|self-signed|CN=|DNS:' \
        "$TLS_DIR"/*.txt \
        2>/dev/null |
        head -n 300 || true

} > "$TLS_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$TLS_DIR/TLS_SUMMARY.txt"

{
    echo "============================================================"
    echo "                  TLS/SSL ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "TLS-enabled services:"
    grep -E \
        '^(443|465|636|8443|993|995|5986)/tcp[[:space:]]+' \
        "$TLS_DIR/nmap_tls.txt" \
        2>/dev/null || true

    echo
    echo "Protocol/cipher indicators:"
    grep -RhiE \
        'SSLv2|SSLv3|TLSv1\.0|TLSv1\.1|TLSv1\.2|TLSv1\.3|RC4|3DES|DES|NULL|EXPORT|MD5|SHA1' \
        "$TLS_DIR"/*.txt \
        2>/dev/null |
        head -n 150 || true

    echo
    echo "Certificate indicators:"
    grep -RhiE \
        'Subject:|Issuer:|Not valid|expired|self-signed|CN=|DNS:' \
        "$TLS_DIR/certificates.txt" \
        2>/dev/null |
        head -n 120 || true

    echo
    echo "Collected files:"
    find "$TLS_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "TLS/SSL enumeration completed."
ok "Results saved to: $TLS_DIR"

echo