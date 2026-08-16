#!/usr/bin/env bash
# CPENT Toolkit - Network Recon / Route Inventory
# Authorized environments only. Enumeration only.
set -u; set -o pipefail
TARGET="${1:-}"; OUT="${2:-}"
[[ -z "$TARGET" || -z "$OUT" ]] && { echo "Usage: $0 <TARGET> <OUTPUT_DIR>"; exit 1; }
mkdir -p "$OUT"
echo "[*] Target: $TARGET"
{
 echo "=== TARGET ==="; echo "$TARGET"
 echo "=== LOCAL INTERFACES ==="; ip -br addr 2>/dev/null || ifconfig 2>/dev/null || true
 echo "=== ROUTES ==="; ip route 2>/dev/null || route -n 2>/dev/null || true
 echo "=== ARP/NEIGHBORS ==="; ip neigh 2>/dev/null || arp -a 2>/dev/null || true
 echo "=== DNS ==="; cat /etc/resolv.conf 2>/dev/null || true
 echo "=== LISTENING ==="; ss -lntup 2>/dev/null || netstat -lntup 2>/dev/null || true
} > "$OUT/network_inventory.txt" 2>&1
if command -v nmap >/dev/null 2>&1; then
  nmap -Pn -n --top-ports 1000 --open -T3 "$TARGET" -oN "$OUT/target_top_ports.txt" 2>&1 || true
fi
echo "[+] Network recon complete: $OUT"