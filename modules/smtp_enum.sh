#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - SMTP Enumeration Module
#
# Usage:
#   ./smtp_enum.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Enumeration only - no credential brute forcing.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

SMTP_DIR="$TARGET_DIR/27_smtp"
mkdir -p "$SMTP_DIR"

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
echo "                    SMTP ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $SMTP_DIR"
echo

# ------------------------------------------------------------
# SMTP service/version detection
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Enumerating SMTP services..."

    nmap \
        -Pn \
        -n \
        -p 25,465,587 \
        -sV \
        --reason \
        "$TARGET" \
        -oN "$SMTP_DIR/service.txt" \
        2>&1

    ok "SMTP service information saved."

else
    warn "Nmap is not installed."
fi

# ------------------------------------------------------------
# SMTP Nmap scripts
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Collecting SMTP capabilities..."

    nmap \
        -Pn \
        -n \
        -p 25,465,587 \
        --script smtp-commands,smtp-ntlm-info \
        "$TARGET" \
        -oN "$SMTP_DIR/nmap_smtp.txt" \
        2>&1

    ok "SMTP capability information saved."

fi

# ------------------------------------------------------------
# SMTP banner
# ------------------------------------------------------------

if command -v nc >/dev/null 2>&1; then

    log "Collecting SMTP banner..."

    {
        for PORT in 25 587; do
            echo "============================================================"
            echo "PORT: $PORT"
            echo "============================================================"

            timeout 5 nc "$TARGET" "$PORT" 2>/dev/null || true

            echo
        done
    } > "$SMTP_DIR/banner.txt"

    ok "SMTP banners saved."

elif command -v ncat >/dev/null 2>&1; then

    log "Collecting SMTP banner..."

    {
        for PORT in 25 587; do
            echo "============================================================"
            echo "PORT: $PORT"
            echo "============================================================"

            timeout 5 ncat "$TARGET" "$PORT" 2>/dev/null || true

            echo
        done
    } > "$SMTP_DIR/banner.txt"

    ok "SMTP banners saved."

else
    warn "nc/ncat is not installed."
fi

# ------------------------------------------------------------
# STARTTLS capability check
# ------------------------------------------------------------

if command -v openssl >/dev/null 2>&1; then

    log "Checking STARTTLS on SMTP..."

    timeout 10 openssl s_client \
        -connect "$TARGET:25" \
        -starttls smtp \
        -servername "$TARGET" \
        </dev/null \
        > "$SMTP_DIR/starttls_25.txt" 2>&1 || true

    timeout 10 openssl s_client \
        -connect "$TARGET:587" \
        -starttls smtp \
        -servername "$TARGET" \
        </dev/null \
        > "$SMTP_DIR/starttls_587.txt" 2>&1 || true

    ok "STARTTLS information saved."

else
    warn "openssl is not installed."
fi

# ------------------------------------------------------------
# Extract findings
# ------------------------------------------------------------

log "Extracting SMTP findings..."

{
    echo "============================================================"
    echo "SMTP FINDINGS"
    echo "============================================================"

    grep -RhiE \
        '220 |250 |EHLO|HELO|STARTTLS|AUTH|VRFY|EXPN|NTLM|Postfix|Exim|Sendmail|Microsoft ESMTP|Exchange' \
        "$SMTP_DIR"/*.txt \
        2>/dev/null |
        head -n 250 || true

} > "$SMTP_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$SMTP_DIR/SMTP_SUMMARY.txt"

{
    echo "============================================================"
    echo "                 SMTP ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "SMTP services:"
    grep -E \
        '^(25|465|587)/tcp[[:space:]]+' \
        "$SMTP_DIR/service.txt" \
        2>/dev/null || true

    echo
    echo "Capabilities:"
    grep -RhiE \
        'STARTTLS|AUTH|VRFY|EXPN|EHLO|HELO' \
        "$SMTP_DIR"/*.txt \
        2>/dev/null |
        head -n 100 || true

    echo
    echo "TLS indicators:"
    grep -RhiE \
        'Protocol|Cipher|subject=|issuer=|Verify return code' \
        "$SMTP_DIR"/starttls_*.txt \
        2>/dev/null |
        head -n 80 || true

    echo
    echo "Collected files:"
    find "$SMTP_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "SMTP enumeration completed."
ok "Results saved to: $SMTP_DIR"

echo