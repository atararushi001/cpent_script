#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - IoT Device Enumeration
#
# Usage:
#   ./iot_enum.sh <TARGET> <OUTPUT_DIR>
#
# Scans common IoT ports, grabs banners, checks default creds.
# Authorized lab/assessment environments only.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
OUT="${2:-}"

if [[ -z "$TARGET" || -z "$OUT" ]]; then
    echo "Usage: $0 <TARGET_IP> <OUTPUT_DIR>"
    exit 1
fi

mkdir -p "$OUT"

BLUE='\033[0;34m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; NC='\033[0m'
log(){ echo -e "${BLUE}[*]${NC} $1"; }
ok(){  echo -e "${GREEN}[+]${NC} $1"; }
warn(){ echo -e "${YELLOW}[!]${NC} $1"; }

echo -e "${CYAN}"
echo "============================================================"
echo "                 IoT DEVICE ENUMERATION"
echo "============================================================"
echo -e "${NC}"
echo "Target: $TARGET"
echo

# ------------------------------------------------------------
# IoT-specific port scan
# ------------------------------------------------------------

log "Scanning common IoT ports..."

IOT_PORTS="21,22,23,25,80,81,443,554,1883,1900,2323,4443,5000,5683,8000,8080,8081,8443,8883,9090,47808,502,503,102,20000,44818"

if command -v nmap >/dev/null 2>&1; then
    nmap -Pn -n -sV -p "$IOT_PORTS" "$TARGET" -oN "$OUT/iot_port_scan.txt" 2>/dev/null
    ok "IoT port scan saved."
else
    warn "nmap not found, skipping port scan."
fi

# ------------------------------------------------------------
# Banner grabbing
# ------------------------------------------------------------

log "Grabbing banners on key ports..."

{
    echo "=== IoT BANNER GRAB ==="
    echo "Target: $TARGET"
    echo "Date: $(date)"
    echo

    for PORT in 23 80 443 554 1883 8080 8443 502; do
        echo "--- Port $PORT ---"
        if command -v nc >/dev/null 2>&1; then
            echo "" | timeout 5 nc -w 3 "$TARGET" "$PORT" 2>/dev/null | head -5 || echo "(no response)"
        elif command -v ncat >/dev/null 2>&1; then
            echo "" | timeout 5 ncat -w 3 "$TARGET" "$PORT" 2>/dev/null | head -5 || echo "(no response)"
        else
            echo "(nc/ncat not available)"
        fi
        echo
    done
} > "$OUT/iot_banners.txt" 2>&1

ok "Banner grab saved."

# ------------------------------------------------------------
# HTTP device web interface
# ------------------------------------------------------------

log "Checking for HTTP web interface..."

{
    echo "=== IoT WEB INTERFACE ==="

    for PORT in 80 443 8080 8443 8000 5000 9090; do
        PROTO="http"
        [[ "$PORT" == "443" || "$PORT" == "8443" ]] && PROTO="https"
        URL="${PROTO}://${TARGET}:${PORT}"

        echo "--- $URL ---"
        if command -v curl >/dev/null 2>&1; then
            curl -skL --max-time 10 -o /dev/null -w "HTTP/%{http_code} Size:%{size_download} Title:" "$URL" 2>/dev/null || true
            # Grab title
            curl -skL --max-time 10 "$URL" 2>/dev/null | grep -ioP '(?<=<title>).*?(?=</title>)' | head -1 || true
        fi
        echo
    done
} > "$OUT/iot_web_interfaces.txt" 2>&1

ok "Web interface check saved."

# ------------------------------------------------------------
# MQTT enumeration (port 1883)
# ------------------------------------------------------------

log "Checking MQTT (port 1883)..."

{
    echo "=== MQTT ENUMERATION ==="

    if command -v mosquitto_sub >/dev/null 2>&1; then
        echo "Attempting anonymous subscription (5 seconds)..."
        timeout 5 mosquitto_sub -h "$TARGET" -t '#' -v 2>/dev/null || echo "(no anonymous access or timeout)"
    else
        echo "mosquitto_sub not installed."
        echo "Manual test:"
        echo "  mosquitto_sub -h $TARGET -t '#' -v"
        echo "  mosquitto_sub -h $TARGET -t '\$SYS/#' -v"
    fi

    echo
    echo "MQTT attack reference:"
    echo "  Subscribe all topics: mosquitto_sub -h $TARGET -t '#' -v"
    echo "  System topics:        mosquitto_sub -h $TARGET -t '\$SYS/#' -v"
    echo "  Publish test:         mosquitto_pub -h $TARGET -t 'test' -m 'hello'"

} > "$OUT/iot_mqtt.txt" 2>&1

ok "MQTT check saved."

# ------------------------------------------------------------
# Modbus/SCADA (port 502)
# ------------------------------------------------------------

log "Checking Modbus/SCADA (port 502)..."

{
    echo "=== MODBUS / SCADA ==="

    if command -v nmap >/dev/null 2>&1; then
        nmap -Pn -n -sV -p 502 --script modbus-discover "$TARGET" 2>/dev/null || true
    fi

    echo
    echo "Modbus attack reference:"
    echo "  nmap --script modbus-discover -p 502 $TARGET"
    echo "  metasploit: use auxiliary/scanner/scada/modbusdetect"
    echo "  metasploit: use auxiliary/scanner/scada/modbus_findunitid"

} > "$OUT/iot_modbus.txt" 2>&1

ok "Modbus check saved."

# ------------------------------------------------------------
# UPnP (port 1900)
# ------------------------------------------------------------

log "Checking UPnP (port 1900)..."

{
    echo "=== UPnP ENUMERATION ==="

    if command -v nmap >/dev/null 2>&1; then
        nmap -Pn -n -sU -p 1900 --script upnp-info "$TARGET" 2>/dev/null || true
    fi

    echo
    echo "UPnP reference:"
    echo "  nmap -sU -p 1900 --script upnp-info $TARGET"

} > "$OUT/iot_upnp.txt" 2>&1

ok "UPnP check saved."

# ------------------------------------------------------------
# Default credential reference
# ------------------------------------------------------------

log "Generating default credential reference..."

{
    echo "============================================================"
    echo "         IoT DEFAULT CREDENTIALS REFERENCE"
    echo "============================================================"
    echo
    echo "Common IoT default credentials to test:"
    echo
    printf "%-20s %-15s %-15s\n" "Device/Service" "Username" "Password"
    printf "%-20s %-15s %-15s\n" "--------------------" "---------------" "---------------"
    printf "%-20s %-15s %-15s\n" "Telnet (general)" "admin" "admin"
    printf "%-20s %-15s %-15s\n" "Telnet (general)" "root" "root"
    printf "%-20s %-15s %-15s\n" "Telnet (general)" "admin" "password"
    printf "%-20s %-15s %-15s\n" "Telnet (general)" "admin" "1234"
    printf "%-20s %-15s %-15s\n" "Telnet (general)" "root" "(empty)"
    printf "%-20s %-15s %-15s\n" "HTTP admin panel" "admin" "admin"
    printf "%-20s %-15s %-15s\n" "HTTP admin panel" "admin" "password"
    printf "%-20s %-15s %-15s\n" "HTTP admin panel" "admin" "12345"
    printf "%-20s %-15s %-15s\n" "MQTT" "(anonymous)" "(no auth)"
    printf "%-20s %-15s %-15s\n" "RTSP camera" "admin" "admin"
    printf "%-20s %-15s %-15s\n" "RTSP camera" "admin" "12345"
    printf "%-20s %-15s %-15s\n" "Modbus" "(no auth)" "(no auth)"
    printf "%-20s %-15s %-15s\n" "UPnP" "(no auth)" "(no auth)"
    echo
    echo "Brute force with hydra:"
    echo "  hydra -l admin -P /usr/share/wordlists/rockyou.txt $TARGET telnet"
    echo "  hydra -l admin -P /usr/share/wordlists/rockyou.txt $TARGET http-get /"

} > "$OUT/iot_default_creds.txt"

ok "Default credential reference saved."

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

{
    echo "============================================================"
    echo "             IoT ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date: $(date)"
    echo
    echo "Collected files:"
    find "$OUT" -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | sort
    echo
    echo "NEXT STEPS:"
    echo "  1. Check web interfaces for command injection, default creds"
    echo "  2. Try telnet with default credentials"
    echo "  3. Test MQTT for anonymous access"
    echo "  4. Extract firmware if available (see firmware_analysis.sh)"
    echo "  5. Pivot from the IoT device into the internal network"
    echo "============================================================"
} > "$OUT/IOT_ENUM_SUMMARY.txt"

ok "IoT enumeration completed."
ok "Results: $OUT"
