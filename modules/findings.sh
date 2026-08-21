#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Findings Engine
#
# Reads enumeration output and creates a concise FINDINGS.txt
#
# Enumeration/analysis only.
# ============================================================

set -u

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

FINDINGS="$TARGET_DIR/FINDINGS.txt"

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m'

log() {
    echo -e "${BLUE}[*]${NC} $1"
}

finding() {
    echo -e "${YELLOW}[!]${NC} $1"
}

section() {
    echo
    echo "============================================================"
    echo "$1"
    echo "============================================================"
}

# Start findings file
cat > "$FINDINGS" <<EOF
============================================================
                 CPENT FINDINGS REPORT
============================================================

Target : $TARGET
Date   : $(date)

This report summarizes potentially interesting enumeration
results. Findings require manual validation.

============================================================
EOF

# ------------------------------------------------------------
# Open ports
# ------------------------------------------------------------

section "OPEN PORTS"

{
    echo
    echo "OPEN PORTS"
    echo "----------"

    if [[ -f "$TARGET_DIR/02_nmap/open_tcp_ports.txt" ]]; then
        cat "$TARGET_DIR/02_nmap/open_tcp_ports.txt"
    else
        echo "No port list found."
    fi
} >> "$FINDINGS"

# ------------------------------------------------------------
# Web
# ------------------------------------------------------------

if [[ -d "$TARGET_DIR/03_web" ]]; then

    section "WEB"

    {
        echo
        echo "WEB"
        echo "----------"

        if grep -RqiE \
            'Apache|nginx|IIS|PHP|WordPress|Laravel|Django|Flask|Express|Tomcat' \
            "$TARGET_DIR/03_web" 2>/dev/null; then

            echo "[+] Web technology indicators detected:"
            grep -RhiE \
                'Apache|nginx|IIS|PHP|WordPress|Laravel|Django|Flask|Express|Tomcat' \
                "$TARGET_DIR/03_web" 2>/dev/null |
                head -n 30
        fi

        if grep -RqiE \
            'Disallow:' \
            "$TARGET_DIR/03_web" 2>/dev/null; then

            echo
            echo "[+] robots.txt contains entries:"
            grep -Rhi 'Disallow:' \
                "$TARGET_DIR/03_web" 2>/dev/null |
                head -n 30
        fi

    } >> "$FINDINGS"

fi

# ------------------------------------------------------------
# SMB
# ------------------------------------------------------------

if [[ -d "$TARGET_DIR/04_smb" ]]; then

    section "SMB"

    {
        echo
        echo "SMB"
        echo "----------"

        if grep -RqiE \
            'Anonymous|Guest|IPC\$|ADMIN\$|C\$|READ|WRITE' \
            "$TARGET_DIR/04_smb" 2>/dev/null; then

            echo "[!] Interesting SMB indicators:"
            grep -RhiE \
                'Anonymous|Guest|IPC\$|ADMIN\$|C\$|READ|WRITE' \
                "$TARGET_DIR/04_smb" 2>/dev/null |
                head -n 50
        fi

    } >> "$FINDINGS"

fi

# ------------------------------------------------------------
# NFS
# ------------------------------------------------------------

if [[ -d "$TARGET_DIR/05_rpc_nfs" ]]; then

    section "RPC / NFS"

    {
        echo
        echo "RPC / NFS"
        echo "----------"

        if [[ -f "$TARGET_DIR/05_rpc_nfs/showmount.txt" ]]; then

            echo "[+] NFS export information:"
            cat "$TARGET_DIR/05_rpc_nfs/showmount.txt"

        fi

        if grep -RqiE \
            'no_root_squash|rw[[:space:]]|root_squash' \
            "$TARGET_DIR/05_rpc_nfs" 2>/dev/null; then

            echo
            echo "[!] NFS permission indicators:"
            grep -RhiE \
                'no_root_squash|rw[[:space:]]|root_squash' \
                "$TARGET_DIR/05_rpc_nfs" 2>/dev/null |
                head -n 30
        fi

    } >> "$FINDINGS"

fi

# ------------------------------------------------------------
# DNS
# ------------------------------------------------------------

if [[ -d "$TARGET_DIR/06_dns" ]]; then

    section "DNS"

    {
        echo
        echo "DNS"
        echo "----------"

        if [[ -f "$TARGET_DIR/06_dns/dns_short.txt" ]]; then
            cat "$TARGET_DIR/06_dns/dns_short.txt"
        fi

        if grep -qiE \
            'ANSWER|AXFR' \
            "$TARGET_DIR/06_dns/zone_transfer.txt" 2>/dev/null; then

            echo
            echo "[!] Review zone-transfer results:"
            grep -Ei \
                'ANSWER|AXFR|SOA' \
                "$TARGET_DIR/06_dns/zone_transfer.txt" 2>/dev/null |
                head -n 30
        fi

    } >> "$FINDINGS"

fi

# ------------------------------------------------------------
# FTP
# ------------------------------------------------------------

if [[ -d "$TARGET_DIR/07_ftp" ]]; then

    section "FTP"

    {
        echo
        echo "FTP"
        echo "----------"

        if grep -RqiE \
            'anonymous.*allowed|Anonymous FTP login allowed|230' \
            "$TARGET_DIR/07_ftp" 2>/dev/null; then

            echo "[!] Possible anonymous FTP access:"
            grep -RhiE \
                'anonymous.*allowed|Anonymous FTP login allowed|230' \
                "$TARGET_DIR/07_ftp" 2>/dev/null |
                head -n 20
        fi

        grep -RhiE \
            'vsftpd|ProFTPD|FileZilla|Pure-FTPd' \
            "$TARGET_DIR/07_ftp" 2>/dev/null |
            head -n 20

    } >> "$FINDINGS"

fi

# ------------------------------------------------------------
# SSH
# ------------------------------------------------------------

if [[ -d "$TARGET_DIR/09_ssh" ]]; then

    section "SSH"

    {
        echo
        echo "SSH"
        echo "----------"

        grep -RhiE \
            'OpenSSH|Dropbear|libssh|SSH-[0-9]' \
            "$TARGET_DIR/09_ssh" 2>/dev/null |
            head -n 30

        echo
        echo "Review SSH algorithms:"
        grep -RhiE \
            'cipher|kex|MAC|host key' \
            "$TARGET_DIR/09_ssh" 2>/dev/null |
            head -n 30

    } >> "$FINDINGS"

fi

# ------------------------------------------------------------
# SMTP
# ------------------------------------------------------------

if [[ -d "$TARGET_DIR/08_smtp" ]]; then

    section "SMTP"

    {
        echo
        echo "SMTP"
        echo "----------"

        grep -RhiE \
            'STARTTLS|AUTH|VRFY|EXPN|open relay|smtp-open-relay' \
            "$TARGET_DIR/08_smtp" 2>/dev/null |
            head -n 50

    } >> "$FINDINGS"

fi

# ------------------------------------------------------------
# LDAP / AD
# ------------------------------------------------------------

if [[ -d "$TARGET_DIR/10_ldap" ]]; then

    section "LDAP"

    {
        echo
        echo "LDAP"
        echo "----------"

        grep -RhiE \
            'defaultNamingContext|rootDomainNamingContext|dnsHostName|namingContexts' \
            "$TARGET_DIR/10_ldap" 2>/dev/null |
            head -n 50

    } >> "$FINDINGS"

fi

if [[ -d "$TARGET_DIR/11_ad" ]]; then

    section "ACTIVE DIRECTORY"

    {
        echo
        echo "ACTIVE DIRECTORY"
        echo "----------"

        grep -RhiE \
            'domain|workgroup|kerberos|domain controller|dnsHostName|namingContext' \
            "$TARGET_DIR/11_ad" 2>/dev/null |
            head -n 50

    } >> "$FINDINGS"

fi

# ------------------------------------------------------------
# General Nmap findings
# ------------------------------------------------------------

section "NMAP SERVICE INFORMATION"

{
    echo
    echo "NMAP SERVICE INFORMATION"
    echo "----------"

    if [[ -f "$TARGET_DIR/02_nmap/services.txt" ]]; then
        grep -E \
            '^[0-9]+/tcp[[:space:]]+open' \
            "$TARGET_DIR/02_nmap/services.txt" 2>/dev/null
    fi

} >> "$FINDINGS"

# ------------------------------------------------------------
# Centralized Credential & Loot Harvester
# ------------------------------------------------------------

section "CREDENTIALS, SECRETS & LOOT HARVEST"

LOOT_FILE="$TARGET_DIR/LOOT_REPORT.txt"

{
    echo "============================================================"
    echo "            CPENT DISCOVERED CREDENTIALS & SECRETS"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo
    echo "--- 1. Potential Passwords, Secrets & Keys ---"
    grep -RhiE \
        'password|passwd|secret|api_key|token|private_key|BEGIN (RSA|OPENSSH) PRIVATE KEY' \
        "$TARGET_DIR" \
        --exclude='*.py' --exclude='*.sh' 2>/dev/null |
        grep -vE '(?i)(nmap|curl|gobuster|nikto|searchsploit|Usage:)' |
        sort -u | head -n 50 || echo "None found."

    echo
    echo "--- 2. Potential Hashes & Tokens ---"
    grep -RhiE \
        '\$krb5tgs\$|\$krb5asrep\$|\$NT\$|[a-f0-9]{32}:[a-f0-9]{32}|[a-f0-9]{32}' \
        "$TARGET_DIR" \
        --exclude='*.py' --exclude='*.sh' 2>/dev/null |
        sort -u | head -n 50 || echo "None found."

    echo
    echo "--- 3. Discovered Users & Accounts ---"
    grep -RhiE \
        'User:|Account:|Username:|Administrator|admin|root|guest' \
        "$TARGET_DIR" \
        --exclude='*.py' --exclude='*.sh' 2>/dev/null |
        grep -vE '(?i)(nmap|curl|Usage:)' |
        sort -u | head -n 50 || echo "None found."

    echo
    echo "--- 4. Unauthenticated / Anonymous Access Leads ---"
    grep -RhiE \
        'Anonymous FTP login allowed|Anonymous access allowed|Null session|No authentication required|ClearFuncs|unauth' \
        "$TARGET_DIR" \
        --exclude='*.py' --exclude='*.sh' 2>/dev/null |
        sort -u | head -n 30 || echo "None found."

    echo "============================================================"
} > "$LOOT_FILE"

cat "$LOOT_FILE" >> "$FINDINGS"
ok "Loot & Credential aggregation saved to: $LOOT_FILE"

# ------------------------------------------------------------
# Files generated
# ------------------------------------------------------------

{
    echo
    echo "============================================================"
    echo "GENERATED OUTPUT"
    echo "============================================================"

    find "$TARGET_DIR" \
        -type f \
        -printf '%P\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"
    echo "END OF FINDINGS"
    echo "============================================================"

} >> "$FINDINGS"

log "Findings report created:"
echo "$FINDINGS"