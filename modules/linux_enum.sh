#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Linux Local Enumeration
# Usage:
#   ./linux_enum.sh
#
# Run on a Linux host after obtaining authorized shell access.
# Enumeration only - does not exploit or modify the system.
# ============================================================

set -u

OUT="${1:-./linux_enum_$(hostname)_$(date +%Y%m%d_%H%M%S)}"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

mkdir -p "$OUT"

log() {
    echo -e "${BLUE}[*]${NC} $1"
}

ok() {
    echo -e "${GREEN}[+]${NC} $1"
}

warn() {
    echo -e "${YELLOW}[!]${NC} $1"
}

run_cmd() {
    local name="$1"
    shift

    {
        echo "============================================================"
        echo "$name"
        echo "============================================================"
        echo
        "$@"
    } > "$OUT/$name.txt" 2>&1 || true
}

echo -e "${CYAN}"
echo "============================================================"
echo "                 LINUX ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Output: $OUT"
echo

# ------------------------------------------------------------
# Identity
# ------------------------------------------------------------

log "Collecting identity information..."

run_cmd "01_identity" bash -c '
echo "[id]"
id

echo
echo "[whoami]"
whoami

echo
echo "[groups]"
groups
'

# ------------------------------------------------------------
# OS information
# ------------------------------------------------------------

log "Collecting OS information..."

run_cmd "02_os" bash -c '
echo "[uname]"
uname -a

echo
echo "[os-release]"
cat /etc/os-release 2>/dev/null || true

echo
echo "[hostname]"
hostname

echo
echo "[kernel]"
uname -r
'

# ------------------------------------------------------------
# Network configuration
# ------------------------------------------------------------

log "Collecting network configuration..."

run_cmd "03_network" bash -c '
echo "[IP addresses]"
ip addr 2>/dev/null || ifconfig 2>/dev/null || true

echo
echo "[Routes]"
ip route 2>/dev/null || route -n 2>/dev/null || true

echo
echo "[DNS]"
cat /etc/resolv.conf 2>/dev/null || true

echo
echo "[Hosts]"
cat /etc/hosts 2>/dev/null || true
'

# ------------------------------------------------------------
# Listening services
# ------------------------------------------------------------

log "Collecting listening services..."

run_cmd "04_listening_services" bash -c '
if command -v ss >/dev/null 2>&1; then
    ss -lntup
elif command -v netstat >/dev/null 2>&1; then
    netstat -lntup
else
    echo "Neither ss nor netstat is available."
fi
'

# ------------------------------------------------------------
# Processes
# ------------------------------------------------------------

log "Collecting running processes..."

run_cmd "05_processes" bash -c '
ps auxww
'

# ------------------------------------------------------------
# Sudo permissions
# ------------------------------------------------------------

log "Checking sudo permissions..."

run_cmd "06_sudo" bash -c '
sudo -n -l
'

# ------------------------------------------------------------
# SUID files
# ------------------------------------------------------------

log "Searching for SUID files..."

run_cmd "07_suid" bash -c '
find / -type f -perm -4000 -ls 2>/dev/null
'

# ------------------------------------------------------------
# SGID files
# ------------------------------------------------------------

log "Searching for SGID files..."

run_cmd "08_sgid" bash -c '
find / -type f -perm -2000 -ls 2>/dev/null
'

# ------------------------------------------------------------
# Linux capabilities
# ------------------------------------------------------------

log "Checking file capabilities..."

run_cmd "09_capabilities" bash -c '
if command -v getcap >/dev/null 2>&1; then
    getcap -r / 2>/dev/null
else
    echo "getcap is not installed."
fi
'

# ------------------------------------------------------------
# Cron jobs
# ------------------------------------------------------------

log "Checking scheduled tasks..."

run_cmd "10_cron" bash -c '
echo "[System cron]"
cat /etc/crontab 2>/dev/null || true

echo
echo "[Cron directories]"
find /etc/cron.d /etc/cron.daily /etc/cron.hourly \
     /etc/cron.weekly /etc/cron.monthly \
     -maxdepth 2 -type f -ls 2>/dev/null || true

echo
echo "[Current user crontab]"
crontab -l 2>/dev/null || true
'

# ------------------------------------------------------------
# Users
# ------------------------------------------------------------

log "Collecting local user information..."

run_cmd "11_users" bash -c '
echo "[passwd]"
cat /etc/passwd 2>/dev/null

echo
echo "[login-capable shells]"
awk -F: '"'"'$7 !~ /(nologin|false)$/ {print}'"'"' /etc/passwd 2>/dev/null || true

echo
echo "[UID 0 accounts]"
awk -F: '"'"'$3 == 0 {print}'"'"' /etc/passwd 2>/dev/null || true
'

# ------------------------------------------------------------
# Groups
# ------------------------------------------------------------

log "Collecting group information..."

run_cmd "12_groups" bash -c '
cat /etc/group 2>/dev/null
'

# ------------------------------------------------------------
# Writable directories
# ------------------------------------------------------------

log "Checking common writable locations..."

run_cmd "13_writable" bash -c '
echo "[Current directory]"
ls -ld .

echo
echo "[/tmp]"
ls -ld /tmp 2>/dev/null || true

echo
echo "[/var/tmp]"
ls -ld /var/tmp 2>/dev/null || true

echo
echo "[World-writable files under common locations]"
find /tmp /var/tmp /opt /srv \
    -type f -perm -0002 -ls 2>/dev/null || true
'

# ------------------------------------------------------------
# Important files permissions
# ------------------------------------------------------------

log "Checking important configuration files..."

run_cmd "14_file_permissions" bash -c '
for file in \
    /etc/passwd \
    /etc/shadow \
    /etc/sudoers \
    /etc/ssh/sshd_config \
    /etc/crontab
do
    if [[ -e "$file" ]]; then
        ls -l "$file"
    fi
done
'

# ------------------------------------------------------------
# Environment
# ------------------------------------------------------------

log "Collecting environment variables..."

run_cmd "15_environment" bash -c '
env
'

# ------------------------------------------------------------
# PATH
# ------------------------------------------------------------

log "Checking PATH..."

run_cmd "16_path" bash -c '
echo "$PATH"

echo
echo "[Writable PATH directories]"
IFS=":" read -ra PATHS <<< "$PATH"

for dir in "${PATHS[@]}"; do
    [[ -d "$dir" ]] || continue

    if [[ -w "$dir" ]]; then
        echo "[WRITABLE] $dir"
    fi
done
'

# ------------------------------------------------------------
# Mounted filesystems
# ------------------------------------------------------------

log "Collecting mounted filesystems..."

run_cmd "17_mounts" bash -c '
mount 2>/dev/null || true

echo
echo "[df]"
df -h 2>/dev/null || true
'

# ------------------------------------------------------------
# Docker / containers
# ------------------------------------------------------------

log "Checking container environment..."

run_cmd "18_containers" bash -c '
echo "[Docker]"
if command -v docker >/dev/null 2>&1; then
    docker --version
    docker ps 2>/dev/null || true
else
    echo "Docker command not available."
fi

echo
echo "[Container indicators]"
cat /proc/1/cgroup 2>/dev/null || true

echo
if [[ -f /.dockerenv ]]; then
    echo "Possible Docker container: /.dockerenv exists"
fi
'

# ------------------------------------------------------------
# Systemd services
# ------------------------------------------------------------

log "Collecting services..."

run_cmd "19_services" bash -c '
if command -v systemctl >/dev/null 2>&1; then
    systemctl list-units --type=service --state=running 2>/dev/null || true
else
    echo "systemctl unavailable."
fi
'

# ------------------------------------------------------------
# Interesting configuration names
# ------------------------------------------------------------

log "Searching selected configuration locations..."

run_cmd "20_config_locations" bash -c '
for directory in /opt /srv /var/www /var/www/html /home; do
    if [[ -d "$directory" ]]; then
        echo "===== $directory ====="
        find "$directory" -maxdepth 3 -type f \
            \( -name "*.conf" -o \
               -name "*.ini" -o \
               -name "*.env" -o \
               -name "*.yaml" -o \
               -name "*.yml" \) \
            -print 2>/dev/null
        echo
    fi
done
'

# ------------------------------------------------------------
# Quick findings
# ------------------------------------------------------------

log "Generating summary..."

SUMMARY="$OUT/SUMMARY.txt"

{
    echo "============================================================"
    echo "                 LINUX ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Hostname : $(hostname 2>/dev/null || echo unknown)"
    echo "User     : $(whoami 2>/dev/null || echo unknown)"
    echo "Date     : $(date)"
    echo

    echo "-------------------- SUDO --------------------"
    grep -v "^$" "$OUT/06_sudo.txt" 2>/dev/null | head -n 40 || true

    echo
    echo "-------------------- SUID --------------------"
    grep -v "^$" "$OUT/07_suid.txt" 2>/dev/null | head -n 40 || true

    echo
    echo "-------------------- CAPABILITIES --------------------"
    grep -v "^$" "$OUT/09_capabilities.txt" 2>/dev/null | head -n 40 || true

    echo
    echo "-------------------- LISTENING SERVICES --------------------"
    grep -E "LISTEN|Local Address" \
        "$OUT/04_listening_services.txt" \
        2>/dev/null | head -n 50 || true

    echo
    echo "-------------------- UID 0 --------------------"
    grep "^[^:]*:[^:]*:0:0:" \
        "$OUT/11_users.txt" \
        2>/dev/null || true

    echo
    echo "-------------------- WRITABLE PATH --------------------"
    grep "\[WRITABLE\]" \
        "$OUT/16_path.txt" \
        2>/dev/null || true

    echo
    echo "-------------------- CONTAINER --------------------"
    grep -Ei "docker|container|dockerenv" \
        "$OUT/18_containers.txt" \
        2>/dev/null | head -n 30 || true

    echo
    echo "Files collected:"
    find "$OUT" -maxdepth 1 -type f \
        -printf '%f\n' 2>/dev/null | sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "Linux enumeration completed."
ok "Results saved to: $OUT"
echo