#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - SMB Enumeration Module
# Usage:
#   ./smb.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / CPENT exam environments only.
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

SMB_DIR="$TARGET_DIR/04_smb"
mkdir -p "$SMB_DIR"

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
echo "                   SMB ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $SMB_DIR"
echo

# ------------------------------------------------------------
# Check required tools
# ------------------------------------------------------------

if ! exists smbclient; then
    warn "smbclient is not installed."
    warn "Install with: sudo apt install smbclient"
else

    # --------------------------------------------------------
    # Anonymous share enumeration
    # --------------------------------------------------------

    log "Enumerating SMB shares anonymously..."

    smbclient -L "//$TARGET" \
        -N \
        > "$SMB_DIR/smbclient_anonymous.txt" 2>&1

    ok "Anonymous share enumeration saved."

    # --------------------------------------------------------
    # SMB server information
    # --------------------------------------------------------

    log "Collecting SMB server information..."

    smbclient -L "//$TARGET" \
        -N \
        -m SMB3 \
        >> "$SMB_DIR/smbclient_anonymous.txt" 2>&1

fi

# ------------------------------------------------------------
# enum4linux-ng
# ------------------------------------------------------------

if exists enum4linux-ng; then

    log "Running enum4linux-ng..."

    enum4linux-ng \
        -A "$TARGET" \
        > "$SMB_DIR/enum4linux-ng.txt" 2>&1

    ok "enum4linux-ng results saved."

else

    warn "enum4linux-ng not installed - skipping."

fi

# ------------------------------------------------------------
# Nmap SMB scripts
# ------------------------------------------------------------

if exists nmap; then

    log "Running Nmap SMB enumeration scripts..."

    nmap \
        -Pn \
        -n \
        -p 139,445 \
        --script smb-protocols,smb-security-mode,smb2-security-mode \
        "$TARGET" \
        -oN "$SMB_DIR/nmap_smb.txt"

    ok "Nmap SMB results saved."

fi

# ------------------------------------------------------------
# Check for common SMB share access
# ------------------------------------------------------------

if exists smbclient; then

    log "Checking whether anonymous access is possible..."

    {
        echo "============================================================"
        echo "ANONYMOUS SMB ACCESS TEST"
        echo "============================================================"
        echo

        smbclient -L "//$TARGET" -N

    } > "$SMB_DIR/anonymous_access.txt" 2>&1

fi

# ------------------------------------------------------------
# RPC client information if available
# ------------------------------------------------------------

if exists rpcclient; then

    log "Checking anonymous RPC access..."

    rpcclient \
        -U "" \
        -N \
        "$TARGET" \
        -c "srvinfo;enumdomusers;enumdomgroups" \
        > "$SMB_DIR/rpcclient_anonymous.txt" 2>&1

    ok "RPC client results saved."

else

    warn "rpcclient not installed - skipping."

fi

# ------------------------------------------------------------
# SMB summary
# ------------------------------------------------------------

SUMMARY="$SMB_DIR/SMB_SUMMARY.txt"

{
    echo "============================================================"
    echo "                    SMB ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Tools available:"
    for tool in smbclient enum4linux-ng rpcclient nmap; do
        if command -v "$tool" >/dev/null 2>&1; then
            echo "[+] $tool"
        else
            echo "[-] $tool not installed"
        fi
    done

    echo
    echo "Collected files:"
    find "$SMB_DIR" -maxdepth 1 -type f \
        -printf '%f\n' 2>/dev/null | sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "SMB enumeration completed."
ok "Results saved to: $SMB_DIR"

echo