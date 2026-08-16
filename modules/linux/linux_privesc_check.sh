#!/usr/bin/env bash
# CPENT Toolkit - Linux Privilege Escalation Triage
# Authorized shell/lab environments only.
# Detection/triage only; does not exploit findings.

set -u
set -o pipefail

OUT="${1:-./linux_privesc}"
mkdir -p "$OUT"

BLUE='\033[0;34m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
log(){ echo -e "${BLUE}[*]${NC} $1"; }
ok(){ echo -e "${GREEN}[+]${NC} $1"; }
warn(){ echo -e "${YELLOW}[!]${NC} $1"; }

echo -e "${CYAN}============================================================"
echo "             LINUX PRIVILEGE ESCALATION TRIAGE"
echo -e "============================================================${NC}"

log "Checking identity and sudo policy..."
{
    echo "=== ID ==="; id
    echo "=== SUDO POLICY ==="; sudo -n -l 2>/dev/null || true
} > "$OUT/01_identity_sudo.txt" 2>&1

log "Checking SUID/SGID binaries..."
find / -xdev -type f \( -perm -4000 -o -perm -2000 \) -ls 2>/dev/null \
    > "$OUT/02_suid_sgid.txt"

log "Checking Linux capabilities..."
if command -v getcap >/dev/null 2>&1; then
    getcap -r / 2>/dev/null > "$OUT/03_capabilities.txt"
else
    echo "getcap not installed." > "$OUT/03_capabilities.txt"
fi

log "Checking writable paths and scheduled-task locations..."
{
    echo "=== WRITABLE /tmp /var/tmp ==="
    find /tmp /var/tmp -maxdepth 2 -writable -ls 2>/dev/null
    echo
    echo "=== CRON ==="
    cat /etc/crontab 2>/dev/null || true
    ls -la /etc/cron.d /etc/cron.daily /etc/cron.hourly /etc/cron.weekly /etc/cron.monthly 2>/dev/null || true
} > "$OUT/04_writable_cron.txt" 2>&1

log "Checking mounted filesystems and containers..."
{
    echo "=== MOUNTS ==="
    findmnt 2>/dev/null || mount
    echo
    echo "=== DOCKER ==="
    ls -l /var/run/docker.sock 2>/dev/null || true
    echo
    echo "=== CONTAINER INDICATORS ==="
    cat /proc/1/cgroup 2>/dev/null || true
} > "$OUT/05_mounts_containers.txt" 2>&1

log "Checking kernel/package information..."
{
    echo "=== KERNEL ==="
    uname -a
    echo
    echo "=== DISTRIBUTION ==="
    cat /etc/os-release 2>/dev/null || true
    echo
    echo "=== INSTALLED SECURITY-RELEVANT PACKAGES ==="
    if command -v dpkg >/dev/null 2>&1; then
        dpkg -l 2>/dev/null | grep -Ei 'sudo|polkit|pkexec|openssh|apache|nginx|docker' || true
    elif command -v rpm >/dev/null 2>&1; then
        rpm -qa 2>/dev/null | grep -Ei 'sudo|polkit|openssh|apache|nginx|docker' || true
    fi
} > "$OUT/06_kernel_packages.txt" 2>&1

log "Creating triage index..."
{
    echo "Potential privilege-escalation indicators:"
    echo
    grep -RhiE \
        'NOPASSWD|suid|sgid|cap_|docker.sock|writable|cron|timer|pkexec|polkit|kernel|cap_sys_admin|cap_setuid' \
        "$OUT"/*.txt 2>/dev/null | head -n 1500 || true
} > "$OUT/07_triage_index.txt"

{
    echo "============================================================"
    echo "LINUX PRIVESC TRIAGE SUMMARY"
    echo "============================================================"
    echo "User: $(id 2>/dev/null || true)"
    echo "Kernel: $(uname -r 2>/dev/null || true)"
    echo "Date: $(date)"
    echo
    cat "$OUT/07_triage_index.txt"
    echo
    echo "IMPORTANT: These are triage indicators. Validate the exact"
    echo "permission, binary, configuration and execution context manually."
    echo
    echo "Collected files:"
    find "$OUT" -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | sort
    echo "============================================================"
} > "$OUT/LINUX_PRIVESC_SUMMARY.txt"

ok "Linux privilege-escalation triage completed."
ok "Results: $OUT"