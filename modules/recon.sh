#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Initial Reconnaissance
#
# Usage:
#   ./recon.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Passive/basic reconnaissance and connectivity checks.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

RECON_DIR="$TARGET_DIR/01_recon"
mkdir -p "$RECON_DIR"

BLUE='\033[0;34m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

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
echo "                 INITIAL RECONNAISSANCE"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $RECON_DIR"
echo

# ------------------------------------------------------------
# Target information
# ------------------------------------------------------------

log "Collecting target information..."

{
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo
    echo "Resolved addresses:"
    getent ahosts "$TARGET" 2>/dev/null || true
} > "$RECON_DIR/target_info.txt"

ok "Target information saved."

# ------------------------------------------------------------
# DNS resolution
# ------------------------------------------------------------

if exists dig; then

    log "Performing DNS lookup..."

    {
        echo "===== A ====="
        dig +short A "$TARGET"

        echo
        echo "===== AAAA ====="
        dig +short AAAA "$TARGET"

        echo
        echo "===== CNAME ====="
        dig +short CNAME "$TARGET"

        echo
        echo "===== NS ====="
        dig +short NS "$TARGET"

    } > "$RECON_DIR/dns.txt" 2>&1

    ok "DNS information saved."

else

    warn "dig not installed - skipping DNS lookup."

fi

# ------------------------------------------------------------
# HTTP/HTTPS basic response
# ------------------------------------------------------------

if exists curl; then

    log "Checking HTTP/HTTPS..."

    {
        echo "============================================================"
        echo "HTTPS"
        echo "============================================================"

        curl -k -sS -I \
            --max-time 8 \
            "https://$TARGET" || true

        echo
        echo "============================================================"
        echo "HTTP"
        echo "============================================================"

        curl -sS -I \
            --max-time 8 \
            "http://$TARGET" || true

    } > "$RECON_DIR/http_headers.txt" 2>&1

    ok "HTTP response information saved."

else

    warn "curl not installed - skipping HTTP check."

fi

# ------------------------------------------------------------
# ICMP connectivity
# ------------------------------------------------------------

if exists ping; then

    log "Checking ICMP connectivity..."

    ping -c 2 -W 2 "$TARGET" \
        > "$RECON_DIR/ping.txt" 2>&1 || true

fi

# ------------------------------------------------------------
# Basic TCP connectivity to common ports
# ------------------------------------------------------------

if exists nc; then

    log "Checking common TCP ports..."

    {
        for PORT in \
            21 22 23 25 53 80 88 110 111 \
            135 139 143 389 443 445 464 587 \
            636 993 995 1433 1521 2049 3306 \
            3389 5432 5900 6379 8080 8443
        do
            if nc -z -w 1 "$TARGET" "$PORT" >/dev/null 2>&1; then
                echo "[+] $PORT/tcp reachable"
            fi
        done
    } > "$RECON_DIR/common_ports.txt"

    ok "Common-port checks saved."

else

    warn "nc not installed - skipping common-port checks."

fi

# ------------------------------------------------------------
# TLS certificate
# ------------------------------------------------------------

if exists openssl; then

    log "Checking TLS certificate..."

    timeout 8 openssl s_client \
        -connect "$TARGET:443" \
        -servername "$TARGET" \
        </dev/null \
        2>/dev/null |
        openssl x509 \
            -noout \
            -subject \
            -issuer \
            -dates \
            -ext subjectAltName \
            > "$RECON_DIR/tls_certificate.txt" 2>&1 || true

    ok "TLS certificate information saved."

else

    warn "openssl not installed - skipping TLS check."

fi

# ------------------------------------------------------------
# Whois
# ------------------------------------------------------------

if exists whois; then

    log "Collecting WHOIS information..."

    whois "$TARGET" \
        > "$RECON_DIR/whois.txt" 2>&1 || true

    ok "WHOIS information saved."

else

    warn "whois not installed - skipping."

fi

# ------------------------------------------------------------
# Nmap host discovery
# ------------------------------------------------------------

if exists nmap; then

    log "Performing initial Nmap host check..."

    nmap \
        -Pn \
        -n \
        --reason \
        -p 80,443,22,21,25,53,445 \
        "$TARGET" \
        -oN "$RECON_DIR/nmap_initial.txt" \
        2>&1

    ok "Initial Nmap check saved."

fi

# ------------------------------------------------------------
# Recon summary
# ------------------------------------------------------------

SUMMARY="$RECON_DIR/RECON_SUMMARY.txt"

{
    echo "============================================================"
    echo "                 INITIAL RECON SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Resolved addresses:"
    getent ahosts "$TARGET" 2>/dev/null | awk '{print $1}' | sort -u

    echo
    echo "Common reachable ports:"
    if [[ -f "$RECON_DIR/common_ports.txt" ]]; then
        cat "$RECON_DIR/common_ports.txt"
    else
        echo "No data."
    fi

    echo
    echo "TLS certificate:"
    if [[ -s "$RECON_DIR/tls_certificate.txt" ]]; then
        cat "$RECON_DIR/tls_certificate.txt"
    else
        echo "No certificate information collected."
    fi

    echo
    echo "Collected files:"
    find "$RECON_DIR" -maxdepth 1 -type f \
        -printf '%f\n' 2>/dev/null | sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "Initial reconnaissance completed."
ok "Results saved to: $RECON_DIR"

echo