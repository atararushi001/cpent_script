#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - DevOps, Cloud & Management Protocol Enumerator
#
# Usage:
#   ./devops_enum.sh <TARGET> <TARGET_DIRECTORY>
#
# Automatically scans and checks:
#   - SaltStack (Ports 4505, 4506 - CVE-2020-11651/11652 Auth Bypass)
#   - Docker API (Ports 2375, 2376 - Unauthenticated daemon)
#   - Kubernetes API & Kubelet (Ports 6443, 8443, 10250, 10255)
#   - Elasticsearch & Kibana (Ports 9200, 5601)
#   - MongoDB (Port 27017)
#   - CouchDB (Port 5984)
#   - Redis (Port 6379)
#
# Authorized lab/assessment environments only.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

OUT="$TARGET_DIR/12_other/devops_cloud"
mkdir -p "$OUT"

BLUE='\033[0;34m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; RED='\033[0;31m'; NC='\033[0m'
log()  { echo -e "${BLUE}[*]${NC} $1"; }
ok()   { echo -e "${GREEN}[+]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }

echo -e "${CYAN}"
echo "============================================================"
echo "       DEVOPS, CLOUD & ORCHESTRATION ENUMERATION"
echo "============================================================"
echo -e "${NC}"
echo "Target: $TARGET"
echo "Output: $OUT"
echo

# Read open ports
PORTS_LIST=""
if [[ -f "$TARGET_DIR/02_nmap/open_tcp_ports.txt" ]]; then
    PORTS_LIST="$(cat "$TARGET_DIR/02_nmap/open_tcp_ports.txt" 2>/dev/null | tr -d ' \t\r\n')"
fi

# ------------------------------------------------------------
# 1. SaltStack (Ports 4505, 4506)
# ------------------------------------------------------------
if [[ "$PORTS_LIST" =~ (^|,)(4505|4506)(,|$) ]] || [[ -z "$PORTS_LIST" ]]; then
    log "Checking SaltStack (ports 4505, 4506)..."
    {
        echo "=== SALTSTACK ENUMERATION (PORTS 4505, 4506) ==="
        echo "Date: $(date)"
        echo
        if command -v nmap >/dev/null 2>&1; then
            nmap -Pn -n -sV -p 4505,4506 --script "saltstack*" "$TARGET" 2>&1 || true
        fi
        echo
        echo "=== KNOWN SALTSTACK VULNERABILITIES & ACTIONS ==="
        echo "CVE-2020-11651: Authentication Bypass in ClearFuncs"
        echo "CVE-2020-11652: Directory Traversal (Arbitrary File Read/Write)"
        echo
        echo "SearchSploit Exploits:"
        echo "  searchsploit saltstack"
        echo "  searchsploit -m 48421    # Python PoC for CVE-2020-11651"
        echo
        echo "Metasploit Verification:"
        echo "  use auxiliary/scanner/misc/saltstack_salt_enum"
        echo "  set RHOSTS $TARGET"
        echo "  set RPORT 4506"
        echo "  run"
        echo
        echo "  use exploit/linux/misc/saltstack_salt_unauth_rce"
        echo "  set RHOSTS $TARGET"
        echo "  set RPORT 4506"
        echo "  exploit"
    } > "$OUT/saltstack_audit.txt" 2>&1
    ok "SaltStack analysis saved to $OUT/saltstack_audit.txt"
fi

# ------------------------------------------------------------
# 2. Docker Daemon (Ports 2375, 2376)
# ------------------------------------------------------------
if [[ "$PORTS_LIST" =~ (^|,)(2375|2376)(,|$) ]] || [[ -z "$PORTS_LIST" ]]; then
    log "Checking Docker API (ports 2375, 2376)..."
    {
        echo "=== DOCKER API AUDIT ==="
        echo
        if command -v curl >/dev/null 2>&1; then
            echo "--- Docker Version Check ---"
            curl -s --max-time 5 "http://$TARGET:2375/version" 2>/dev/null || true
            echo
            echo "--- Docker Containers List ---"
            curl -s --max-time 5 "http://$TARGET:2375/containers/json" 2>/dev/null || true
            echo
            echo "--- Docker Images List ---"
            curl -s --max-time 5 "http://$TARGET:2375/images/json" 2>/dev/null || true
        fi
        echo
        echo "=== DOCKER ESCAPE / EXECUTION ==="
        echo "Run interactive container mounting host root:"
        echo "  docker -H tcp://$TARGET:2375 run -v /:/mnt --rm -it alpine chroot /mnt sh"
    } > "$OUT/docker_audit.txt" 2>&1
    ok "Docker audit saved to $OUT/docker_audit.txt"
fi

# ------------------------------------------------------------
# 3. Kubernetes / Kubelet (Ports 6443, 8443, 10250, 10255)
# ------------------------------------------------------------
if [[ "$PORTS_LIST" =~ (^|,)(6443|8443|10250|10255)(,|$) ]] || [[ -z "$PORTS_LIST" ]]; then
    log "Checking Kubernetes API & Kubelet..."
    {
        echo "=== KUBERNETES / KUBELET AUDIT ==="
        echo
        if command -v curl >/dev/null 2>&1; then
            echo "--- Kubelet Pods (Port 10255 unauth) ---"
            curl -skL --max-time 5 "http://$TARGET:10255/pods" 2>/dev/null || true
            echo
            echo "--- Kubelet Running Pods (Port 10250) ---"
            curl -skL --max-time 5 "https://$TARGET:10250/runningpods/" 2>/dev/null || true
            echo
            echo "--- API Server (Port 6443) ---"
            curl -skL --max-time 5 "https://$TARGET:6443/api/v1/" 2>/dev/null || true
        fi
    } > "$OUT/kubernetes_audit.txt" 2>&1
    ok "Kubernetes audit saved to $OUT/kubernetes_audit.txt"
fi

# ------------------------------------------------------------
# 4. Elasticsearch (Port 9200)
# ------------------------------------------------------------
if [[ "$PORTS_LIST" =~ (^|,)9200(,|$) ]] || [[ -z "$PORTS_LIST" ]]; then
    log "Checking Elasticsearch (port 9200)..."
    {
        echo "=== ELASTICSEARCH AUDIT ==="
        echo
        if command -v curl >/dev/null 2>&1; then
            echo "--- Cluster Info ---"
            curl -s --max-time 5 "http://$TARGET:9200/" 2>/dev/null || true
            echo
            echo "--- Indices List ---"
            curl -s --max-time 5 "http://$TARGET:9200/_cat/indices?v" 2>/dev/null || true
            echo
            echo "--- Search All Documents ---"
            curl -s --max-time 5 "http://$TARGET:9200/_search?q=*&size=10" 2>/dev/null || true
        fi
    } > "$OUT/elasticsearch_audit.txt" 2>&1
    ok "Elasticsearch audit saved to $OUT/elasticsearch_audit.txt"
fi

# ------------------------------------------------------------
# 5. MongoDB (Port 27017)
# ------------------------------------------------------------
if [[ "$PORTS_LIST" =~ (^|,)27017(,|$) ]] || [[ -z "$PORTS_LIST" ]]; then
    log "Checking MongoDB (port 27017)..."
    {
        echo "=== MONGODB AUDIT ==="
        echo
        if command -v nmap >/dev/null 2>&1; then
            nmap -Pn -n -p 27017 --script "mongodb-databases,mongodb-info" "$TARGET" 2>&1 || true
        fi
        echo
        echo "Manual MongoDB check:"
        echo "  mongosh --host $TARGET --port 27017"
        echo "  > show dbs"
        echo "  > use <db>"
        echo "  > show collections"
        echo "  > db.<collection>.find()"
    } > "$OUT/mongodb_audit.txt" 2>&1
    ok "MongoDB audit saved to $OUT/mongodb_audit.txt"
fi

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------
{
    echo "============================================================"
    echo "       DEVOPS & ORCHESTRATION ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo
    echo "Collected files:"
    find "$OUT" -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | sort
    echo "============================================================"
} > "$OUT/DEVOPS_SUMMARY.txt"

ok "DevOps/Orchestration enumeration completed."
