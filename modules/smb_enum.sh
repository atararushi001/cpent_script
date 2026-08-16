#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - SMB Enumeration Module
#
# Usage:
#   ./smb_enum.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Enumeration only - no password brute forcing.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

SMB_DIR="$TARGET_DIR/24_smb"
mkdir -p "$SMB_DIR"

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
echo "                     SMB ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $SMB_DIR"
echo

# ------------------------------------------------------------
# SMB ports / service detection
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Checking SMB ports..."

    nmap \
        -Pn \
        -n \
        -p 139,445 \
        -sV \
        --reason \
        "$TARGET" \
        -oN "$SMB_DIR/ports.txt" \
        2>&1

    ok "SMB port information saved."

else
    warn "Nmap is not installed."
fi

# ------------------------------------------------------------
# Nmap SMB scripts
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Running SMB discovery scripts..."

    nmap \
        -Pn \
        -n \
        -p 139,445 \
        --script \
        smb-os-discovery,\
smb-protocols,\
smb-security-mode,\
smb2-security-mode,\
smb2-time \
        "$TARGET" \
        -oN "$SMB_DIR/nmap_smb.txt" \
        2>&1

    ok "Nmap SMB results saved."

fi

# ------------------------------------------------------------
# Anonymous share listing
# ------------------------------------------------------------

if command -v smbclient >/dev/null 2>&1; then

    log "Checking anonymous SMB share listing..."

    smbclient \
        -L "//$TARGET" \
        -N \
        > "$SMB_DIR/anonymous_shares.txt" 2>&1 || true

    ok "Anonymous share check saved."

else
    warn "smbclient is not installed."
fi

# ------------------------------------------------------------
# RPC anonymous domain information
# ------------------------------------------------------------

if command -v rpcclient >/dev/null 2>&1; then

    log "Checking anonymous RPC information..."

    rpcclient \
        -U "" \
        -N \
        "$TARGET" \
        -c "srvinfo;enumdomains;querydominfo" \
        > "$SMB_DIR/rpc_anonymous.txt" 2>&1 || true

    ok "RPC information saved."

else
    warn "rpcclient is not installed."
fi

# ------------------------------------------------------------
# SMB protocol information
# ------------------------------------------------------------

log "Extracting SMB protocol/security indicators..."

{
    echo "============================================================"
    echo "SMB PROTOCOL / SECURITY"
    echo "============================================================"

    grep -RhiE \
        'SMBv1|SMB2|SMB3|signing|message signing|dialects|NTLM|Kerberos|Guest|Anonymous' \
        "$SMB_DIR"/*.txt \
        2>/dev/null |
        head -n 150 || true

} > "$SMB_DIR/protocol_security.txt"

# ------------------------------------------------------------
# Share findings
# ------------------------------------------------------------

log "Extracting share information..."

{
    echo "============================================================"
    echo "SMB SHARES"
    echo "============================================================"

    cat "$SMB_DIR/anonymous_shares.txt" 2>/dev/null || true

    echo
    echo "RPC:"
    cat "$SMB_DIR/rpc_anonymous.txt" 2>/dev/null || true

} > "$SMB_DIR/share_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$SMB_DIR/SMB_SUMMARY.txt"

{
    echo "============================================================"
    echo "                  SMB ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "SMB ports:"
    grep -E \
        '^139/tcp[[:space:]]+|^445/tcp[[:space:]]+' \
        "$SMB_DIR/ports.txt" \
        2>/dev/null || true

    echo
    echo "Anonymous share result:"
    if [[ -s "$SMB_DIR/anonymous_shares.txt" ]]; then
        cat "$SMB_DIR/anonymous_shares.txt"
    else
        echo "No result."
    fi

    echo
    echo "Protocol/security indicators:"
    cat "$SMB_DIR/protocol_security.txt" 2>/dev/null || true

    echo
    echo "Domain indicators:"
    grep -RhiE \
        'domain|workgroup|Domain Name|NetBIOS|OS=' \
        "$SMB_DIR"/*.txt \
        2>/dev/null |
        head -n 80 || true

    echo
    echo "Collected files:"
    find "$SMB_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "SMB enumeration completed."
ok "Results saved to: $SMB_DIR"

echo