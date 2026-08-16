#!/usr/bin/env bash
# CPENT Toolkit - Local Linux Enumeration
# Run after obtaining authorized shell access on a Linux target.
# Enumeration only; no privilege escalation/exploitation.

set -u
set -o pipefail

OUT="${1:-./linux_enum}"
mkdir -p "$OUT"

BLUE='\033[0;34m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
log(){ echo -e "${BLUE}[*]${NC} $1"; }
ok(){ echo -e "${GREEN}[+]${NC} $1"; }
warn(){ echo -e "${YELLOW}[!]${NC} $1"; }

echo -e "${CYAN}============================================================"
echo "                  LINUX ENUMERATION"
echo -e "============================================================${NC}"
echo "Output: $OUT"
echo

log "Collecting identity and system information..."
{
    echo "=== ID ==="; id
    echo "=== WHOAMI ==="; whoami
    echo "=== HOSTNAME ==="; hostname
    echo "=== KERNEL ==="; uname -a
    echo "=== OS ==="; cat /etc/os-release 2>/dev/null || true
    echo "=== UPTIME ==="; uptime 2>/dev/null || true
} > "$OUT/system.txt" 2>&1

log "Collecting network information..."
{
    echo "=== INTERFACES ==="; ip addr 2>/dev/null || ifconfig 2>/dev/null || true
    echo "=== ROUTES ==="; ip route 2>/dev/null || route -n 2>/dev/null || true
    echo "=== LISTENING SOCKETS ==="; ss -lntup 2>/dev/null || netstat -lntup 2>/dev/null || true
    echo "=== DNS ==="; cat /etc/resolv.conf 2>/dev/null || true
} > "$OUT/network.txt" 2>&1

log "Collecting users/groups..."
{
    echo "=== CURRENT USER ==="; id
    echo "=== USERS ==="; getent passwd 2>/dev/null || cat /etc/passwd
    echo "=== GROUPS ==="; getent group 2>/dev/null || cat /etc/group
    echo "=== SUDO ==="
    sudo -n -l 2>/dev/null || echo "sudo -n -l unavailable or requires authentication"
} > "$OUT/users_groups.txt" 2>&1

log "Checking scheduled tasks and services..."
{
    echo "=== SYSTEMD SERVICES ==="
    systemctl list-units --type=service --state=running 2>/dev/null || true
    echo
    echo "=== TIMERS ==="
    systemctl list-timers --all 2>/dev/null || true
    echo
    echo "=== CRON ==="
    ls -la /etc/cron* 2>/dev/null || true
    cat /etc/crontab 2>/dev/null || true
} > "$OUT/services_scheduled.txt" 2>&1

log "Checking privilege-related file permissions..."
{
    echo "=== SUID ==="
    find / -xdev -type f -perm -4000 -ls 2>/dev/null
    echo
    echo "=== SGID ==="
    find / -xdev -type f -perm -2000 -ls 2>/dev/null
    echo
    echo "=== FILE CAPABILITIES ==="
    command -v getcap >/dev/null 2>&1 && getcap -r / 2>/dev/null || true
} > "$OUT/privilege_files.txt" 2>&1

log "Checking common credential/config locations..."
{
    echo "=== WORLD/OTHER READABLE CONFIG CANDIDATES ==="
    find /etc /opt /var/www /srv -xdev -type f \
        \( -name "*.conf" -o -name "*.config" -o -name "*.ini" -o -name "*.env" \) \
        -readable 2>/dev/null | head -n 1000
    echo
    echo "=== SSH CONFIG DIRECTORY ==="
    ls -la /etc/ssh 2>/dev/null || true
    echo
    echo "=== WEB ROOTS ==="
    find /var/www /srv -maxdepth 3 -type f 2>/dev/null | head -n 1000
} > "$OUT/config_candidates.txt" 2>&1

{
    echo "============================================================"
    echo "LINUX ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Hostname: $(hostname 2>/dev/null || true)"
    echo "User: $(id 2>/dev/null || true)"
    echo "Date: $(date)"
    echo
    echo "Interesting privilege indicators:"
    grep -Ehi 'sudo|suid|sgid|cap_' "$OUT/users_groups.txt" "$OUT/privilege_files.txt" 2>/dev/null | head -n 500 || true
    echo
    echo "Listening services:"
    grep -E 'LISTEN|LISTENING' "$OUT/network.txt" 2>/dev/null | head -n 300 || true
    echo
    echo "Collected files:"
    find "$OUT" -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | sort
    echo "============================================================"
} > "$OUT/LINUX_ENUM_SUMMARY.txt"

ok "Linux enumeration completed."
ok "Results: $OUT"