#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - ASCII Network Topology Mapper
#
# Usage:
#   ./network_map.sh <OUTPUT_BASE_DIR>
#
# Reads all nmap output files and discovered hosts to
# draw an ASCII network topology showing pivot routes.
#
# Example:
#   ./network_map.sh ./output
#
# Authorized lab/assessment environments only.
# ============================================================

set -u

OUTPUT_BASE="${1:-./output}"

CYAN='\033[0;36m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
RED='\033[0;31m'; BLUE='\033[0;34m'; NC='\033[0m'

ok()   { echo -e "${GREEN}[+]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }
info() { echo -e "${BLUE}[*]${NC} $1"; }
hit()  { echo -e "${RED}[!!!]${NC} $1"; }

echo -e "${CYAN}"
echo "╔══════════════════════════════════════════════════════════╗"
echo "║         ASCII NETWORK TOPOLOGY MAPPER                   ║"
echo "╚══════════════════════════════════════════════════════════╝"
echo -e "${NC}"
echo "Scanning output directory: $OUTPUT_BASE"
echo

if [[ ! -d "$OUTPUT_BASE" ]]; then
    warn "Output directory not found: $OUTPUT_BASE"
    echo "Usage: $0 <output_base_dir>"
    exit 1
fi

# ─────────────────────────────────────────────
# Collect all discovered hosts
# ─────────────────────────────────────────────
declare -A HOSTS     # IP → OS type
declare -A SERVICES  # IP → services string
declare -A STATUS    # IP → pwned/active/discovered

# Scan output directories for target IPs
for TARGET_DIR in "$OUTPUT_BASE"/*/; do
    [[ -d "$TARGET_DIR" ]] || continue
    IP=$(basename "$TARGET_DIR")

    # Validate looks like an IP
    [[ "$IP" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || continue

    HOSTS["$IP"]="unknown"
    STATUS["$IP"]="discovered"

    # Detect OS from nmap results
    NMAP_FILE=$(find "$TARGET_DIR" -name "*.xml" -o -name "services.txt" -o -name "nmap_*.txt" 2>/dev/null | head -n1)
    if [[ -n "$NMAP_FILE" ]]; then
        if grep -qi "windows\|microsoft" "$NMAP_FILE" 2>/dev/null; then
            HOSTS["$IP"]="windows"
        elif grep -qi "linux\|ubuntu\|debian\|centos\|kali" "$NMAP_FILE" 2>/dev/null; then
            HOSTS["$IP"]="linux"
        fi

        # Extract key services
        SVC=""
        grep -qi "22/open" "$NMAP_FILE" 2>/dev/null && SVC="${SVC}SSH "
        grep -qi "80/open\|443/open" "$NMAP_FILE" 2>/dev/null && SVC="${SVC}HTTP "
        grep -qi "445/open\|139/open" "$NMAP_FILE" 2>/dev/null && SVC="${SVC}SMB "
        grep -qi "3389/open" "$NMAP_FILE" 2>/dev/null && SVC="${SVC}RDP "
        grep -qi "1433/open" "$NMAP_FILE" 2>/dev/null && SVC="${SVC}MSSQL "
        grep -qi "3306/open" "$NMAP_FILE" 2>/dev/null && SVC="${SVC}MySQL "
        grep -qi "389/open\|636/open" "$NMAP_FILE" 2>/dev/null && SVC="${SVC}LDAP "
        grep -qi "53/open" "$NMAP_FILE" 2>/dev/null && SVC="${SVC}DNS "
        SERVICES["$IP"]="${SVC:-unknown}"
    fi

    # Check if pwned (proof file exists)
    if find "$TARGET_DIR" -name "proof.txt" -o -name "local.txt" 2>/dev/null | grep -q .; then
        STATUS["$IP"]="PWNED"
    elif find "$TARGET_DIR" -name "shell_evidence.txt" 2>/dev/null | grep -q .; then
        STATUS["$IP"]="ACCESS"
    fi
done

# Also look for internal hosts discovered via ARP/pivoting
for POSTEX_FILE in $(find "$OUTPUT_BASE" -name "03_network.txt" -o -name "arp_scan.txt" 2>/dev/null); do
    while IFS= read -r line; do
        IP=$(echo "$line" | grep -oP '\b\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}\b' | head -n1)
        [[ -n "$IP" && -z "${HOSTS[$IP]:-}" ]] && HOSTS["$IP"]="unknown" && STATUS["$IP"]="arp-discovered"
    done < "$POSTEX_FILE"
done

# ─────────────────────────────────────────────
# Detect subnets and group hosts
# ─────────────────────────────────────────────
declare -A SUBNETS  # subnet → list of IPs

for IP in "${!HOSTS[@]}"; do
    SUBNET=$(echo "$IP" | cut -d. -f1-3)
    SUBNETS["$SUBNET"]="${SUBNETS[$SUBNET]:-} $IP"
done

# ─────────────────────────────────────────────
# Get Kali/attacker info
# ─────────────────────────────────────────────
KALI_TUN=$(ip addr show tun0 2>/dev/null | grep 'inet ' | awk '{print $2}' | cut -d/ -f1)
KALI_ETH=$(ip addr show eth0 2>/dev/null | grep 'inet ' | awk '{print $2}' | cut -d/ -f1)
KALI_IP="${KALI_TUN:-${KALI_ETH:-KALI}}"

# ─────────────────────────────────────────────
# Draw ASCII Map
# ─────────────────────────────────────────────
MAP_FILE="$OUTPUT_BASE/NETWORK_MAP.txt"

os_icon() {
    case "${1:-}" in
        windows) echo "🪟 WIN" ;;
        linux)   echo "🐧 LIN" ;;
        *)       echo "❓ UNK" ;;
    esac
}

status_icon() {
    case "${1:-}" in
        PWNED)          echo "💀 PWNED" ;;
        ACCESS)         echo "🎯 ACCESS" ;;
        arp-discovered) echo "👁  ARP" ;;
        *)              echo "🔍 FOUND" ;;
    esac
}

{
echo "╔══════════════════════════════════════════════════════════════════════════╗"
echo "║                    CPENT NETWORK TOPOLOGY MAP                           ║"
echo "║                    Generated: $(date)                    ║"
echo "╚══════════════════════════════════════════════════════════════════════════╝"
echo
echo "  ┌─────────────────────┐"
echo "  │   ATTACKER (KALI)   │"
echo "  │   $KALI_IP           │"
echo "  └──────────┬──────────┘"
echo "             │ VPN/TUN0"
echo "             │"

# Draw each subnet
for SUBNET in $(echo "${!SUBNETS[@]}" | tr ' ' '\n' | sort); do
    SUBNET_HOSTS="${SUBNETS[$SUBNET]}"
    HOST_LIST=($SUBNET_HOSTS)
    HOST_COUNT="${#HOST_LIST[@]}"

    echo "  ┌─────────────────────────────────────────────────────────────┐"
    printf "  │  NETWORK SEGMENT: %s.0/24 (%d hosts)%*s│\n" \
        "$SUBNET" "$HOST_COUNT" $((36 - ${#SUBNET} - ${#HOST_COUNT})) ""

    for IP in $(echo "$SUBNET_HOSTS" | tr ' ' '\n' | sort -t. -k4 -n); do
        [[ -z "$IP" ]] && continue
        OS="${HOSTS[$IP]:-unknown}"
        SVC="${SERVICES[$IP]:-?}"
        ST="${STATUS[$IP]:-discovered}"
        OS_ICON=$(os_icon "$OS")
        ST_ICON=$(status_icon "$ST")
        printf "  │    ├─ %-16s  %-8s  %-40s  %s%*s│\n" \
            "$IP" "$OS_ICON" "${SVC:0:38}" "$ST_ICON" 1 ""
    done | head -c 3000

    echo "  └─────────────────────────────────────────────────────────────┘"
    echo "             │"
    echo "             │ (pivot route)"
    echo "             │"
done

echo
echo "Legend:"
echo "  💀 PWNED   = proof.txt found"
echo "  🎯 ACCESS  = shell obtained"
echo "  👁  ARP    = discovered via ARP/pivot"
echo "  🔍 FOUND   = nmap discovered"
echo
echo "Total hosts: ${#HOSTS[@]}"
echo "Subnets    : ${#SUBNETS[@]}"
} | tee "$MAP_FILE"

# ─────────────────────────────────────────────
# Also generate a simple text inventory
# ─────────────────────────────────────────────
INVENTORY_FILE="$OUTPUT_BASE/HOST_INVENTORY.txt"
{
    printf "%-18s %-10s %-8s %-45s\n" "IP" "STATUS" "OS" "SERVICES"
    printf "%-18s %-10s %-8s %-45s\n" "──────────────────" "──────────" "────────" "─────────────────────────────────────────────"
    for IP in $(echo "${!HOSTS[@]}" | tr ' ' '\n' | sort -t. -k1,1n -k2,2n -k3,3n -k4,4n); do
        printf "%-18s %-10s %-8s %-45s\n" \
            "$IP" \
            "${STATUS[$IP]:-?}" \
            "${HOSTS[$IP]:-?}" \
            "${SERVICES[$IP]:-?}"
    done
} > "$INVENTORY_FILE"

echo
ok "Network map → $MAP_FILE"
ok "Host inventory → $INVENTORY_FILE"
echo
info "ProxyChains scan through pivot:"
echo "  proxychains4 nmap -sT -Pn -p 22,80,443,445,3389 <INTERNAL_SUBNET>/24"
