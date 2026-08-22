#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - OT / ICS & SCADA Protocol Scanner
#
# Usage:
#   ./scada_enum.sh <TARGET_IP> [OUTPUT_DIR]
#
# Protocols Scanned:
#   Modbus (502), Siemens S7 (102), DNP3 (20000), BACnet (47808),
#   EtherNet/IP (44818), IEC 60870-5-104 (2404), Niagara Fox (1911/4911),
#   PCWorx (1962), ProConOS (20547), OMRON FINS (9600)
#
# Authorized lab/assessment environments only.
# ============================================================

set -u

TARGET="${1:-}"
OUT="${2:-/tmp/scada_${TARGET//./_}_$(date +%s)}"

if [[ -z "$TARGET" ]]; then
    echo "Usage: $0 <TARGET_IP> [OUTPUT_DIR]"
    echo "  Example: $0 10.10.10.10 ./scada_results"
    exit 1
fi

mkdir -p "$OUT"

CYAN='\033[0;36m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
RED='\033[0;31m'; BLUE='\033[0;34m'; NC='\033[0m'

ok()   { echo -e "${GREEN}[+]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }
info() { echo -e "${BLUE}[*]${NC} $1"; }
hit()  { echo -e "${RED}[!!!]${NC} $1"; }
label(){ echo -e "\n${CYAN}━━━ $1 ━━━${NC}"; }

echo -e "${CYAN}"
echo "╔══════════════════════════════════════════════════════════╗"
echo "║          OT / ICS & SCADA PROTOCOL SCANNER              ║"
echo "║     Modbus | Siemens S7 | DNP3 | BACnet | EtherNet/IP    ║"
echo "╚══════════════════════════════════════════════════════════╝"
echo -e "${NC}"
echo "Target Target : $TARGET"
echo "Output Directory: $OUT"
echo

# ─────────────────────────────────────────────
# 1. Port Identification for ICS / SCADA
# ─────────────────────────────────────────────
label "1. PROBING INDUSTRIAL CONTROL PORTS"

SCADA_PORTS="102,502,1911,1962,2404,4911,9600,20000,20547,44818,47808"

info "Scanning common SCADA TCP & UDP ports..."
nmap -sT -sU -p "T:$SCADA_PORTS,U:47808,44818,9600" -Pn --open "$TARGET" -oN "$OUT/scada_ports.txt" 2>/dev/null
cat "$OUT/scada_ports.txt" | grep -E "open|PORT"
echo

# ─────────────────────────────────────────────
# 2. Targeted Protocol Enumeration
# ─────────────────────────────────────────────

# Modbus (Port 502)
if grep -q "502/tcp" "$OUT/scada_ports.txt"; then
    label "2. MODBUS PROTOCOL ENUMERATION (TCP 502)"
    hit "Active Modbus PLC detected!"
    info "Running Nmap Modbus discovery & unit ID enum scripts..."
    nmap -p 502 --script modbus-discover,modbus-enum-words "$TARGET" -oN "$OUT/modbus_enum.txt" 2>/dev/null
    cat "$OUT/modbus_enum.txt" | grep -A 10 -i "modbus"

    info "Python Modbus interaction helper (pymodbus / ssvb):"
    cat << 'MDEOF'
  # Read Coils or Holding Registers:
  python3 -c "
from pymodbus.client import ModbusTcpClient
client = ModbusTcpClient('TARGET_IP', port=502)
client.connect()
rr = client.read_holding_registers(0, 10, slave=1)
print('[+] Registers:', rr.registers if hasattr(rr, 'registers') else rr)
client.close()
"
MDEOF
fi

# Siemens S7comm (Port 102)
if grep -q "102/tcp" "$OUT/scada_ports.txt"; then
    label "3. SIEMENS S7COMM PLC AUDIT (TCP 102)"
    hit "Active Siemens SIMATIC S7 detected!"
    nmap -p 102 --script s7-info "$TARGET" -oN "$OUT/s7_info.txt" 2>/dev/null
    cat "$OUT/s7_info.txt" | grep -A 12 -i "s7"

    info "Snap7 / S7-PLC interaction commands:"
    echo "  # Dump PLC info via snap7:"
    echo "  python3 -c \"import snap7; plc = snap7.client.Client(); plc.connect('TARGET_IP', 0, 1); print(plc.get_cpu_info()); plc.disconnect()\""
fi

# BACnet (Port 47808 UDP)
if grep -qiE "47808/.*open" "$OUT/scada_ports.txt"; then
    label "4. BACNET BUILDING AUTOMATION AUDIT (UDP 47808)"
    hit "Active BACnet Building Controller detected!"
    nmap -sU -p 47808 --script bacnet-info "$TARGET" -oN "$OUT/bacnet_info.txt" 2>/dev/null
    cat "$OUT/bacnet_info.txt" | grep -A 10 -i "bacnet"
fi

# EtherNet/IP & CIP (Port 44818)
if grep -qiE "44818/.*open" "$OUT/scada_ports.txt"; then
    label "5. ETHERNET/IP & CIP CONTROLLER AUDIT (Port 44818)"
    hit "Active Rockwell / Allen-Bradley EtherNet/IP device detected!"
    nmap -p 44818 --script enip-info "$TARGET" -oN "$OUT/enip_info.txt" 2>/dev/null
    cat "$OUT/enip_info.txt" | grep -A 10 -i "enip"
fi

# ─────────────────────────────────────────────
# 3. SCADA Attack & Safety Checklist
# ─────────────────────────────────────────────
label "6. SCADA / OT OPERATIONAL SAFETY GUIDELINES"
cat << 'OTREF'
  [!] CRITICAL: Industrial controllers (PLCs/RTUs) can crash on aggressive TCP SYN scans.
      Always use targeted -sT (TCP connect) or designated protocol libraries.

  [1] Protocol Identification Quick Reference:
    • Port 502   : Modbus (Read/Write coil & register states without authentication)
    • Port 102   : Siemens S7comm (Extract CPU Model, Firmware, Hardware specs)
    • Port 47808 : BACnet (Building Automation: HVAC, lighting, physical door controls)
    • Port 44818 : EtherNet/IP (Allen-Bradley PLCs)
    • Port 20000 : DNP3 (Electric utility grid, substation automation)

  [2] Metasploit SCADA Modules:
    • auxiliary/scanner/scada/modbusclient
    • auxiliary/admin/scada/modbus_findevil
    • auxiliary/scanner/scada/s7_enum
OTREF

echo
ok "SCADA & OT assessment completed → $OUT"
