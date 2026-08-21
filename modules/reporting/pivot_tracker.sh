#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Live Engagement & Network Tracker
#
# Usage:
#   ./pivot_tracker.sh host   add <IP> <HOSTNAME> <STATUS> <OS> [NOTES]
#   ./pivot_tracker.sh route  add <FROM_IP> <TO_SUBNET> <VIA_TOOL> <PORT>
#   ./pivot_tracker.sh cred   add <HOST/DOMAIN> <USER> <PASSWORD/HASH> <PRIVILEGE>
#   ./pivot_tracker.sh flag   add <HOST_IP> <FLAG_VALUE> <SERVICE> <SCREENSHOT_FILE>
#   ./pivot_tracker.sh status
#   ./pivot_tracker.sh export [OUTPUT_DIR]
#
# Authorized lab/assessment environments only.
# ============================================================

set -u
set -o pipefail

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TRACK_DIR="$BASE_DIR/output/engagement_state"
mkdir -p "$TRACK_DIR"

HOSTS_FILE="$TRACK_DIR/hosts.csv"
ROUTES_FILE="$TRACK_DIR/routes.csv"
CREDS_FILE="$TRACK_DIR/credentials.csv"
FLAGS_FILE="$TRACK_DIR/flags.csv"

# Initialize CSV headers if missing
[[ -f "$HOSTS_FILE" ]] || echo "IP,Hostname,Status,OS,Notes,DiscoveredDate" > "$HOSTS_FILE"
[[ -f "$ROUTES_FILE" ]] || echo "FromIP,ToSubnet,ViaTool,Port,Status" > "$ROUTES_FILE"
[[ -f "$CREDS_FILE" ]] || echo "HostOrDomain,Username,SecretOrHash,Privilege,Notes" > "$CREDS_FILE"
[[ -f "$FLAGS_FILE" ]] || echo "HostIP,FlagValue,Service,Screenshot,Timestamp" > "$FLAGS_FILE"

CYAN='\033[0;36m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; RED='\033[0;31m'; NC='\033[0m'

banner() {
    echo -e "${CYAN}"
    echo "============================================================"
    echo "         CPENT LIVE ENGAGEMENT & PIVOT TRACKER"
    echo "============================================================"
    echo -e "${NC}"
}

usage() {
    banner
    echo "Usage:"
    echo "  $0 host  add <IP> <HOSTNAME> <STATUS> <OS> [NOTES]"
    echo "  $0 route add <FROM_IP> <TO_SUBNET> <VIA_TOOL> <PORT>"
    echo "  $0 cred  add <HOST/DOMAIN> <USER> <SECRET/HASH> <PRIVILEGE>"
    echo "  $0 flag  add <HOST_IP> <FLAG_VALUE> <SERVICE> <SCREENSHOT_FILE>"
    echo "  $0 status"
    echo "  $0 export [OUTPUT_DIR]"
    echo
    echo "Examples:"
    echo "  $0 host add 10.10.10.10 web-dmz COMPROMISED Linux 'Dual-homed to 172.16.20.0/24'"
    echo "  $0 route add 10.10.10.10 172.16.20.0/24 chisel-socks 1080"
    echo "  $0 cred add lab.com sqlsvc 'Summer2024!' 'Domain User / SPN'"
    echo "  $0 flag add 172.16.20.5 'flag{dc_root_proof}' SMB proof_dc.png"
    echo "  $0 status"
    exit 1
}

cmd_host() {
    local action="${1:-}"
    shift || true
    if [[ "$action" == "add" ]]; then
        [[ $# -ge 4 ]] || usage
        local ip="$1" host="$2" st="$3" os="$4" notes="${5:-None}"
        echo "$ip,$host,$st,$os,$notes,$(date)" >> "$HOSTS_FILE"
        echo -e "${GREEN}[+] Host recorded: $ip ($host) [$st]${NC}"
    else
        usage
    fi
}

cmd_route() {
    local action="${1:-}"
    shift || true
    if [[ "$action" == "add" ]]; then
        [[ $# -ge 4 ]] || usage
        local from="$1" subnet="$2" tool="$3" port="$4"
        echo "$from,$subnet,$tool,$port,ACTIVE" >> "$ROUTES_FILE"
        echo -e "${GREEN}[+] Pivot Route recorded: $from ➔ $subnet via $tool (Port $port)${NC}"
    else
        usage
    fi
}

cmd_cred() {
    local action="${1:-}"
    shift || true
    if [[ "$action" == "add" ]]; then
        [[ $# -ge 4 ]] || usage
        local domain="$1" user="$2" secret="$3" priv="$4" notes="${5:-None}"
        echo "$domain,$user,$secret,$priv,$notes" >> "$CREDS_FILE"
        echo -e "${GREEN}[+] Credential recorded: $domain\\$user ($priv)${NC}"
    else
        usage
    fi
}

cmd_flag() {
    local action="${1:-}"
    shift || true
    if [[ "$action" == "add" ]]; then
        [[ $# -ge 4 ]] || usage
        local ip="$1" flag="$2" svc="$3" ss="$4"
        echo "$ip,$flag,$svc,$ss,$(date)" >> "$FLAGS_FILE"
        echo -e "${GREEN}[+] FLAG RECORDED: $ip -> $flag ($svc) [Proof: $ss]${NC}"
    else
        usage
    fi
}

cmd_status() {
    banner
    echo -e "${BLUE}=== 1. DISCOVERED & COMPROMISED HOSTS ===${NC}"
    if [[ -f "$HOSTS_FILE" ]]; then
        column -s, -t < "$HOSTS_FILE" 2>/dev/null || cat "$HOSTS_FILE"
    fi
    echo
    echo -e "${BLUE}=== 2. ACTIVE PIVOT TUNNELS & NETWORK MAP ===${NC}"
    if [[ -f "$ROUTES_FILE" ]]; then
        column -s, -t < "$ROUTES_FILE" 2>/dev/null || cat "$ROUTES_FILE"
    fi
    echo
    echo -e "${BLUE}=== 3. HARVESTED CREDENTIALS ===${NC}"
    if [[ -f "$CREDS_FILE" ]]; then
        column -s, -t < "$CREDS_FILE" 2>/dev/null || cat "$CREDS_FILE"
    fi
    echo
    echo -e "${BLUE}=== 4. CAPTURED PROOF FLAGS ===${NC}"
    if [[ -f "$FLAGS_FILE" ]]; then
        column -s, -t < "$FLAGS_FILE" 2>/dev/null || cat "$FLAGS_FILE"
    fi
    echo
}

cmd_export() {
    local out="${1:-$BASE_DIR/output/engagement_state/REPORT_SUMMARY.md}"
    mkdir -p "$(dirname "$out")"
    {
        echo "# CPENT Engagement State & Attack Narrative Log"
        echo "Generated: $(date)"
        echo
        echo "## 1. Network Topology & Pivot Hops"
        echo "| Pivot Host | Reachable Subnet | Tunnel Tool | Local Port | Status |"
        echo "|---|---|---|---|---|"
        tail -n +2 "$ROUTES_FILE" | while IFS=, read -r f s t p st; do
            echo "| $f | $s | $t | $p | $st |"
        done
        echo
        echo "## 2. Compromised Target Hosts"
        echo "| IP | Hostname | Status | OS | Notes |"
        echo "|---|---|---|---|---|"
        tail -n +2 "$HOSTS_FILE" | while IFS=, read -r ip h st os n d; do
            echo "| $ip | $h | $st | $os | $n |"
        done
        echo
        echo "## 3. Harvested Credentials & Hashes"
        echo "| Domain / Host | Username | Secret / NTLM Hash | Privilege Level | Notes |"
        echo "|---|---|---|---|---|"
        tail -n +2 "$CREDS_FILE" | while IFS=, read -r d u s p n; do
            echo "| $d | $u | $s | $p | $n |"
        done
        echo
        echo "## 4. Captured Exam Flags & Evidence"
        echo "| Host IP | Flag Proof | Exploited Service | Screenshot File | Timestamp |"
        echo "|---|---|---|---|---|"
        tail -n +2 "$FLAGS_FILE" | while IFS=, read -r ip f svc ss ts; do
            echo "| $ip | \`$f\` | $svc | $ss | $ts |"
        done
    } > "$out"
    echo -e "${GREEN}[+] Full attack narrative and tables exported to: $out${NC}"
}

CATEGORY="${1:-status}"
shift || true

case "$CATEGORY" in
    host)   cmd_host "$@" ;;
    route)  cmd_route "$@" ;;
    cred)   cmd_cred "$@" ;;
    flag)   cmd_flag "$@" ;;
    status) cmd_status ;;
    export) cmd_export "$@" ;;
    *)      usage ;;
esac
