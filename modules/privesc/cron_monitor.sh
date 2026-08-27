#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Live Cron & Process Monitor
#
# Usage (on compromised Linux target):
#   ./cron_monitor.sh [INTERVAL_SECONDS] [DURATION_MINUTES]
#
# Watches for new root processes spawned at intervals.
# Used to catch PrivEsc via cron jobs / writable scripts.
#
# Example:
#   ./cron_monitor.sh 2 5    # Check every 2s for 5 minutes
#   ./cron_monitor.sh 1      # Check every 1s indefinitely
#
# Authorized lab/assessment environments only.
# ============================================================

set -u

INTERVAL="${1:-2}"
DURATION_MIN="${2:-10}"
DURATION_SEC=$((DURATION_MIN * 60))

CYAN='\033[0;36m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
RED='\033[0;31m'; BLUE='\033[0;34m'; NC='\033[0m'

ok()   { echo -e "${GREEN}[+]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }
info() { echo -e "${BLUE}[*]${NC} $1"; }
hit()  { echo -e "${RED}[!!!]${NC} $1"; }

echo -e "${CYAN}"
echo "============================================================"
echo "         LIVE CRON / PROCESS MONITOR (pspy-lite)"
echo "============================================================"
echo -e "${NC}"
echo "Interval : ${INTERVAL}s"
echo "Duration : ${DURATION_MIN} minutes"
echo "Started  : $(date)"
echo
warn "Press Ctrl+C to stop early."
echo

# ─────────────────────────────────────────────
# Check if pspy is available first (preferred)
# ─────────────────────────────────────────────
PSPY_PATH=""
for candidate in /tmp/pspy64 /tmp/pspy /opt/pspy64 ./pspy64 ./pspy; do
    if [[ -x "$candidate" ]]; then
        PSPY_PATH="$candidate"
        break
    fi
done

if [[ -n "$PSPY_PATH" ]]; then
    ok "pspy found at: $PSPY_PATH"
    info "Running pspy for ${DURATION_MIN} minutes..."
    timeout "${DURATION_SEC}" "$PSPY_PATH" -pf -i "${INTERVAL}000" 2>/dev/null
    exit 0
fi

warn "pspy not found. Using fallback process snapshot diff method."
warn "For best results, download pspy:"
echo "  wget https://github.com/DominicBreuker/pspy/releases/latest/download/pspy64 -O /tmp/pspy64"
echo "  chmod +x /tmp/pspy64 && /tmp/pspy64"
echo

# ─────────────────────────────────────────────
# Fallback: /proc snapshot diff
# ─────────────────────────────────────────────

TMP_DIR=$(mktemp -d 2>/dev/null || echo "/tmp/.mon_$$")
mkdir -p "$TMP_DIR"
PREV_SNAP="$TMP_DIR/prev"
CURR_SNAP="$TMP_DIR/curr"
LOG_FILE="$TMP_DIR/new_procs.log"
echo "New Processes Detected - $(date)" > "$LOG_FILE"

snapshot_procs() {
    # Collect all running process cmdlines
    for pid in /proc/[0-9]*/; do
        local pid_num="${pid%/}"
        pid_num="${pid_num##*/proc/}"
        local cmdline
        cmdline=$(cat "${pid}/cmdline" 2>/dev/null | tr '\0' ' ')
        local uid
        uid=$(cat "${pid}/status" 2>/dev/null | awk '/^Uid:/{print $2}')
        if [[ -n "$cmdline" ]]; then
            echo "${pid_num} [UID:${uid:-?}] ${cmdline}"
        fi
    done 2>/dev/null | sort
}

info "Taking initial process snapshot..."
snapshot_procs > "$PREV_SNAP"
ok "Baseline captured. Monitoring for new processes every ${INTERVAL}s..."
echo

START_TIME=$(date +%s)
ITERATIONS=0

while true; do
    sleep "$INTERVAL"
    ITERATIONS=$((ITERATIONS + 1))
    ELAPSED=$(( $(date +%s) - START_TIME ))

    snapshot_procs > "$CURR_SNAP"

    # Find lines in current but not in previous (new processes)
    NEW_PROCS=$(comm -13 "$PREV_SNAP" "$CURR_SNAP" 2>/dev/null)

    if [[ -n "$NEW_PROCS" ]]; then
        TIMESTAMP=$(date '+%H:%M:%S')
        echo -e "\n${RED}[!!!] [$TIMESTAMP] NEW PROCESS(ES) DETECTED:${NC}"
        echo "$NEW_PROCS" | while read -r line; do
            echo "  $line"
            # Flag processes running as root (UID 0)
            if echo "$line" | grep -q "\[UID:0\]"; then
                hit "ROOT process: $line"
            fi
        done
        echo "$NEW_PROCS" >> "$LOG_FILE"
        echo
    else
        printf "\r[*] Iteration %d | Elapsed: %ds | No new procs" "$ITERATIONS" "$ELAPSED"
    fi

    # Check if a writable cron script can be exploited
    if [[ $((ITERATIONS % 30)) -eq 0 ]]; then
        echo
        info "Checking for writable cron script files..."
        # Null-delimited find + read avoids word-splitting a path that
        # contains spaces into two nonexistent halves.
        while IFS= read -r -d '' f; do
            if [[ -w "$f" ]]; then
                hit "Writable cron/interesting file: $f"
                echo "  Consider replacing with: echo 'chmod +s /bin/bash' >> $f"
            fi
        done < <(find /etc/cron* /var/spool/cron /tmp /opt -type f -print0 2>/dev/null)
    fi

    cp "$CURR_SNAP" "$PREV_SNAP" 2>/dev/null

    # Check duration
    if [[ "$DURATION_MIN" -gt 0 && "$ELAPSED" -ge "$DURATION_SEC" ]]; then
        echo
        ok "Duration reached (${DURATION_MIN} min). Stopping."
        break
    fi
done

echo
ok "Process log saved to: $LOG_FILE"
echo
info "Key findings:"
grep "UID:0" "$LOG_FILE" 2>/dev/null | head -n 20 || echo "  No root processes captured."
