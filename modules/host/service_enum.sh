#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Service-Specific Enumeration
#
# Usage:
#   ./service_enum.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Enumeration only - no credential attacks or exploitation.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

ENUM_DIR="$TARGET_DIR/host/02_service_enum"
mkdir -p "$ENUM_DIR"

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
echo "                 SERVICE-SPECIFIC ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $ENUM_DIR"
echo

NMAP="$TARGET_DIR/host/01_recon/nmap_services.txt"

if [[ ! -f "$NMAP" ]]; then
    warn "Host reconnaissance results not found."
    echo "Run host_recon.sh first."
    exit 1
fi

# ------------------------------------------------------------
# Identify open ports
# ------------------------------------------------------------

PORTS="$ENUM_DIR/open_ports.txt"

grep -E \
    '^[0-9]+/(tcp|udp)[[:space:]]+open' \
    "$NMAP" |
awk -F'/' '{print $1}' |
sort -nu > "$PORTS"

log "Open ports discovered: $(wc -l < "$PORTS")"

# ------------------------------------------------------------
# SMB / Windows file sharing
# ------------------------------------------------------------

if grep -Eq '(^|[[:space:]])(139|445)/(tcp|udp)[[:space:]]+open' "$NMAP"; then

    log "Enumerating SMB..."

    if command -v nmap >/dev/null 2>&1; then
        nmap \
            -Pn \
            -n \
            -p 139,445 \
            --script \
                smb-protocols,\
                smb-security-mode,\
                smb2-security-mode,\
                smb2-capabilities,\
                smb-os-discovery,\
                smb-enum-domains,\
                smb-enum-users \
            "$TARGET" \
            -oN "$ENUM_DIR/smb_nmap.txt" \
            2>&1 || true
    fi

    if command -v smbclient >/dev/null 2>&1; then
        smbclient \
            -L "//$TARGET" \
            -N \
            > "$ENUM_DIR/smbclient_null.txt" \
            2>&1 || true
    fi

    if command -v rpcclient >/dev/null 2>&1; then
        rpcclient \
            -U "" \
            -N \
            "$TARGET" \
            -c "srvinfo;enumdomains;querydominfo" \
            > "$ENUM_DIR/rpc_null_session.txt" \
            2>&1 || true
    fi

    ok "SMB enumeration saved."
fi

# ------------------------------------------------------------
# FTP
# ------------------------------------------------------------

if grep -Eq '(^|[[:space:]])21/tcp[[:space:]]+open' "$NMAP"; then

    log "Enumerating FTP..."

    if command -v nmap >/dev/null 2>&1; then
        nmap \
            -Pn \
            -n \
            -p 21 \
            --script ftp-syst,ftp-anon \
            "$TARGET" \
            -oN "$ENUM_DIR/ftp_nmap.txt" \
            2>&1 || true
    fi

    ok "FTP enumeration saved."
fi

# ------------------------------------------------------------
# SSH
# ------------------------------------------------------------

if grep -Eq '(^|[[:space:]])22/tcp[[:space:]]+open' "$NMAP"; then

    log "Enumerating SSH..."

    if command -v nmap >/dev/null 2>&1; then
        nmap \
            -Pn \
            -n \
            -p 22 \
            --script ssh2-enum-algos,ssh-hostkey \
            "$TARGET" \
            -oN "$ENUM_DIR/ssh_nmap.txt" \
            2>&1 || true
    fi

    if command -v ssh-keyscan >/dev/null 2>&1; then
        ssh-keyscan \
            -T 5 \
            -p 22 \
            "$TARGET" \
            > "$ENUM_DIR/ssh_hostkeys.txt" \
            2>/dev/null || true
    fi

    ok "SSH enumeration saved."
fi

# ------------------------------------------------------------
# DNS
# ------------------------------------------------------------

if grep -Eq '(^|[[:space:]])53/(tcp|udp)[[:space:]]+open' "$NMAP"; then

    log "Enumerating DNS..."

    if command -v nmap >/dev/null 2>&1; then
        nmap \
            -Pn \
            -n \
            -p 53 \
            --script dns-nsid,dns-recursion \
            "$TARGET" \
            -oN "$ENUM_DIR/dns_nmap.txt" \
            2>&1 || true
    fi

    if command -v dig >/dev/null 2>&1; then
        {
            echo "NS:"
            dig @"$TARGET" NS . +time=2 +tries=1 2>/dev/null || true
            echo
            echo "SOA:"
            dig @"$TARGET" SOA . +time=2 +tries=1 2>/dev/null || true
        } > "$ENUM_DIR/dns_queries.txt"
    fi

    ok "DNS enumeration saved."
fi

# ------------------------------------------------------------
# SMTP
# ------------------------------------------------------------

if grep -Eq '(^|[[:space:]])(25|465|587)/tcp[[:space:]]+open' "$NMAP"; then

    log "Enumerating SMTP..."

    if command -v nmap >/dev/null 2>&1; then
        nmap \
            -Pn \
            -n \
            -p 25,465,587 \
            --script smtp-commands,smtp-ntlm-info \
            "$TARGET" \
            -oN "$ENUM_DIR/smtp_nmap.txt" \
            2>&1 || true
    fi

    ok "SMTP enumeration saved."
fi

# ------------------------------------------------------------
# LDAP
# ------------------------------------------------------------

if grep -Eq '(^|[[:space:]])(389|636)/tcp[[:space:]]+open' "$NMAP"; then

    log "Enumerating LDAP metadata..."

    if command -v nmap >/dev/null 2>&1; then
        nmap \
            -Pn \
            -n \
            -p 389,636 \
            --script ldap-rootdse \
            "$TARGET" \
            -oN "$ENUM_DIR/ldap_nmap.txt" \
            2>&1 || true
    fi

    ok "LDAP enumeration saved."
fi

# ------------------------------------------------------------
# SNMP
# ------------------------------------------------------------

if grep -Eq '(^|[[:space:]])161/udp[[:space:]]+open' "$NMAP"; then

    log "Enumerating SNMP metadata..."

    if command -v nmap >/dev/null 2>&1; then
        nmap \
            -Pn \
            -n \
            -sU \
            -p 161 \
            --script snmp-info \
            "$TARGET" \
            -oN "$ENUM_DIR/snmp_nmap.txt" \
            2>&1 || true
    fi

    ok "SNMP enumeration saved."
fi

# ------------------------------------------------------------
# NFS / RPC
# ------------------------------------------------------------

if grep -Eq '(^|[[:space:]])(111|2049)/(tcp|udp)[[:space:]]+open' "$NMAP"; then

    log "Enumerating RPC/NFS..."

    if command -v nmap >/dev/null 2>&1; then
        nmap \
            -Pn \
            -n \
            -p 111,2049 \
            --script rpcinfo,nfs-showmount,nfs-ls \
            "$TARGET" \
            -oN "$ENUM_DIR/nfs_rpc_nmap.txt" \
            2>&1 || true
    fi

    if command -v showmount >/dev/null 2>&1; then
        showmount \
            -e "$TARGET" \
            > "$ENUM_DIR/showmount.txt" \
            2>&1 || true
    fi

    ok "RPC/NFS enumeration saved."
fi

# ------------------------------------------------------------
# Databases
# ------------------------------------------------------------

if grep -Eq '(^|[[:space:]])(3306|5432|6379|27017)/tcp[[:space:]]+open' "$NMAP"; then

    log "Collecting database service metadata..."

    if command -v nmap >/dev/null 2>&1; then
        nmap \
            -Pn \
            -n \
            -sV \
            -p 3306,5432,6379,27017 \
            "$TARGET" \
            -oN "$ENUM_DIR/database_services.txt" \
            2>&1 || true
    fi

    ok "Database service metadata saved."
fi

# ------------------------------------------------------------
# RDP / WinRM
# ------------------------------------------------------------

if grep -Eq '(^|[[:space:]])(3389|5985|5986)/tcp[[:space:]]+open' "$NMAP"; then

    log "Enumerating Windows remote-management metadata..."

    if command -v nmap >/dev/null 2>&1; then
        nmap \
            -Pn \
            -n \
            -sV \
            -p 3389,5985,5986 \
            --script rdp-enum-encryption,rdp-ntlm-info,http-title,http-headers \
            "$TARGET" \
            -oN "$ENUM_DIR/windows_remote_services.txt" \
            2>&1 || true
    fi

    ok "Windows remote-service metadata saved."
fi

# ------------------------------------------------------------
# General service/version index
# ------------------------------------------------------------

log "Creating service enumeration index..."

INDEX="$ENUM_DIR/service_findings.txt"

{
    echo "============================================================"
    echo "SERVICE ENUMERATION FINDINGS"
    echo "============================================================"

    grep -RhiE \
        'open|version|anonymous|guest|domain|workgroup|share|protocol|authentication|security|encryption|certificate|recursion|export|rootdse|mount|exported' \
        "$ENUM_DIR"/*.txt \
        2>/dev/null |
        head -n 1500 || true

} > "$INDEX"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$ENUM_DIR/SERVICE_ENUM_SUMMARY.txt"

{
    echo "============================================================"
    echo "             SERVICE ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo
    echo "Open ports:"
    cat "$PORTS"
    echo
    echo "Service-specific results:"
    cat "$INDEX"
    echo
    echo "IMPORTANT:"
    echo "Enumeration results are evidence for subsequent manual"
    echo "assessment. No credential guessing or exploitation is"
    echo "performed by this module."
    echo
    echo "Collected files:"
    find "$ENUM_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort
    echo
    echo "============================================================"

} > "$SUMMARY"

ok "Service-specific enumeration completed."
ok "Results saved to: $ENUM_DIR"

echo